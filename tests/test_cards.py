"""Actualización del conocimiento sin tocar código: propuesta, aprobación, comprobación, caché y reversión."""
import pytest

from nevadia.cards import CardError

DEMO = {
    "id": "aguacerales-sendero", "titulo": "Permanecer en el sendero en Aguacerales", "estacion": "aguacerales",
    "tipo": "norma", "contenido": "En Aguacerales se debe permanecer en el sendero y evitar afectar la vegetación.",
    "fuente": {"documento": "Presentación oficial del reto (UTON)", "detalle": "Diapositiva 7"},
    "pregunta_prueba": "¿Puedo salir del sendero en Aguacerales?",
}


def test_full_update_cycle_with_rollback(engine):
    q = DEMO["pregunta_prueba"]
    before = engine.ask(q, use_llm=False, use_cache=False)
    assert before["status"] == "abstained"
    v0 = engine.kb.kb_version

    p1 = engine.cards.propose(DEMO, "prueba")
    assert p1["status"] == "pendiente"
    assert engine.ask(q, use_llm=False, use_cache=False)["status"] == "abstained", "pendiente no debe usarse"

    engine.cards.approve(p1["id"], p1["version"], "Revisor de prueba")
    assert engine.kb.kb_version == v0 + 1
    after = engine.ask(q, use_llm=False)
    assert after["status"] == "answered"
    assert any(c.get("card_id") == f"{p1['id']}@{p1['version']}" for c in after["citations"])
    assert "evitar afectar la vegetacion" in after["answer"]["text"].lower().replace("ó", "o"), "debe responder con el contenido"

    v2 = dict(DEMO, contenido="En Aguacerales se debe permanecer siempre en el sendero señalizado y evitar afectar la vegetación.")
    p2 = engine.cards.propose(v2, "prueba")
    engine.cards.approve(p2["id"], p2["version"], "Revisor de prueba")
    cached = engine.ask(q, use_llm=False)
    assert not cached.get("cached"), "la caché debe invalidarse con la nueva versión"
    assert any(c.get("card_id") == f"{p2['id']}@{p2['version']}" for c in cached["citations"])

    rb = engine.cards.retire(p2["id"], "Revisor de prueba")
    assert rb["restored_version"] == p1["version"]
    restored = engine.ask(q, use_llm=False, use_cache=False)
    assert any(c.get("card_id") == f"{p1['id']}@{p1['version']}" for c in restored["citations"])

    engine.cards.retire(p1["id"], "Revisor de prueba")
    assert engine.ask(q, use_llm=False, use_cache=False)["status"] == "abstained"
    actions = [a["action"] for a in engine.cards.audit()]
    assert {"propuesta", "aprobación", "retiro"} <= set(actions)


@pytest.mark.parametrize("bad", [
    {k: v for k, v in DEMO.items() if k != "fuente"},
    dict(DEMO, estacion="marte"),
    dict(DEMO, tipo="rumor"),
    dict(DEMO, contenido="corto"),
    dict(DEMO, tipo="aviso"),  # un aviso necesita vigencia
])
def test_invalid_cards_are_rejected(engine, bad):
    with pytest.raises(CardError):
        engine.cards.propose(bad, "prueba")


def test_contradiction_warning_on_proposal(engine):
    card = dict(DEMO, id="area-prueba", tipo="cientifico", estacion="general",
                contenido="El Parque Nacional Natural Los Nevados tiene cerca de 70.000 hectáreas de páramo protegidas.",
                pregunta_prueba="¿Cuántas hectáreas tiene el parque?")
    r = engine.cards.propose(card, "prueba")
    assert r["warnings"], "debe advertir la diferencia con las cifras del guion"


def test_expired_notice_is_not_used(engine):
    card = dict(DEMO, id="aviso-vencido", tipo="aviso", estacion="brisas",
                contenido="Aviso de prueba: el punto de información de Brisas atiende en horario especial.",
                pregunta_prueba="¿Cuál es el horario hoy en Brisas?", vigencia={"hasta": "2020-01-01"})
    p = engine.cards.propose(card, "prueba")
    engine.cards.approve(p["id"], p["version"], "Revisor de prueba")
    r = engine.ask("¿Cuál es el horario hoy en Brisas?", use_llm=False, use_cache=False)
    assert r["status"] == "abstained", "un aviso vencido no debe presentarse como vigente"
    engine.cards.retire(p["id"], "Revisor de prueba")
