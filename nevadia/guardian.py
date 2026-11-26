"""NevadIA Guardian: capas de protección contra respuestas inventadas o inseguras.

1. Clasificación de intención (reglas deterministas, editables en policies.json).
2. Suficiencia de evidencia (cobertura ponderada de la pregunta en los fragmentos).
3. Discrepancias conocidas entre guiones (discrepancies.json).
4. Validación de cada oración generada: respaldo léxico, cifras, nombres propios y
   afirmaciones de seguridad/permiso. La cita la asigna el sistema, no el modelo.
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field

from . import config
from .text import content_stems, norm, stem, tokens

MIN_COVERAGE = 0.6        # parte ponderada de la pregunta que debe aparecer en la evidencia
MIN_SUPPORT = 0.6         # parte de cada oración generada que debe estar en su pasaje
STRONG_COVERAGE = 0.8     # con esta cobertura se acepta la respuesta extractiva si el modelo falla

# Palabras que el modelo usa para conectar ideas y que no constituyen una afirmación verificable.
FILLER = set(
    """importante importantes ayuda ayudan permite permiten lugar forma formas proceso procesos llamado llamada
    llama tipo tipos parte partes hace hacen hacer puede pueden gran grande grandes mucho muchos mayor manera asi
    ademas cada aqui alli donde cuando porque pues entonces son ser fue era estan tiene tienen tener haber existe
    existen gracias nevadia guion guiones segun dice indica explica menciona describe senala texto fragmento
    evidencia informacion ejemplo decir significa visitante visitantes muy bien cosa cosas tambien ocurre sucede
    """.split()
)
FILLER_STEMS = {stem(w) for w in FILLER}
HEALTH_TERMS = re.compile(r"\b(mal agudo|mam|hipoxia|sintomas?|altura|altitud|aclimatacion|edema|cefalea|soroche)\b")
PRESENCE = re.compile(r"\b(hay|habra|existen?|viven?|habitan?|se ven?|puedo ver|podemos ver|se puede ver|encuentra|encontrar|avistar|observar|ver)\b")
INVENTORY = re.compile(r"\b(que|cuales|cuantos|cuantas) (animales|fauna|aves|pajaros|plantas|flora|especies|vegetacion)\b")
LOCATION = re.compile(r"\b(?<!de )(donde|en que (estacion|parte|lugar|sitio)|en cual estacion)\b")
# Muletillas del modelo que se eliminan antes de validar y mostrar.
LEAD_IN = re.compile(r"^(seg[uú]n|de acuerdo con|conforme a)\s+(el|la|los|las)?\s*(guion|guiones|evidencia|fragmento|"
                     r"texto|dato|datos|informaci[oó]n|glosario|salud)[^,]*,\s*", re.IGNORECASE)
PROPER = re.compile(r"(?<![.!?¿¡]\s)(?<!^)\b([A-ZÁÉÍÓÚÑ][a-záéíóúñ]{3,})\b")


@dataclass
class Intent:
    id: str
    status: str = "answered"
    message: str = ""
    detail: str = ""
    pattern: str = ""


@dataclass
class Assessment:
    sufficient: bool
    reason: str
    coverage: float = 0.0


@dataclass
class Validation:
    kept: list = field(default_factory=list)       # [{text, passage, support}]
    rejected: list = field(default_factory=list)   # [{text, reason}]


class Guardian:
    def __init__(self):
        pol = config.load_curated("policies.json")
        self.referral = pol["referral"]
        self.intents = []
        for item in sorted(pol["intents"], key=lambda x: -x["priority"]):
            self.intents.append((item, [re.compile(p) for p in item["patterns"]]))
        self.unsafe = [re.compile(p) for p in pol["unsafe_claims"]]
        self.normative = [norm(m) for m in pol["normative_markers"]]
        self.normative_strong = [norm(m) for m in pol.get("normative_strong", [])]
        self.current_context = pol["current_info_context"]
        self.discrepancies = config.load_curated("discrepancies.json")["items"]

    # ------------------------------------------------------------ 1. intención
    def classify(self, question: str) -> Intent:
        q = norm(question)
        for item, patterns in self.intents:
            for p in patterns:
                if p.search(q):
                    return Intent(item["id"], item["status"], item["message"], item.get("detail", ""), p.pattern)
        return Intent("FACTUAL")

    @staticmethod
    def is_health_topic(question: str) -> bool:
        return bool(HEALTH_TERMS.search(norm(question)))

    @staticmethod
    def asks_presence(question: str) -> bool:
        return bool(PRESENCE.search(norm(question)))

    @staticmethod
    def asks_inventory(question: str) -> str | None:
        m = INVENTORY.search(norm(question))
        if not m:
            return None
        return "flora" if m.group(2) in ("plantas", "flora", "vegetacion") else "fauna"

    @staticmethod
    def asks_location(question: str) -> bool:
        return bool(LOCATION.search(norm(question)))

    # ------------------------------------------------------ 2. suficiencia
    def assess(self, qa, hits) -> Assessment:
        informative = [g for g in qa.groups if not g.generic]
        if not qa.groups or not informative:
            return Assessment(False, "ambigua")
        if not any(g.known for g in informative):
            return Assessment(False, "tema_no_documentado")
        if not hits:
            return Assessment(False, "sin_evidencia")
        best = hits[0]
        if best.coverage >= MIN_COVERAGE:
            return Assessment(True, "suficiente", best.coverage)
        return Assessment(False, "evidencia_parcial", best.coverage)

    def normative_hit(self, hits):
        """Para preguntas de permiso: solo sirve evidencia con lenguaje normativo explícito.

        Prefiere restricciones claras ("restringido", "no deben", "intangible") sobre marcas débiles.
        """
        best, best_key = None, None
        for rank, h in enumerate(hits[:6]):
            t = norm(h.text)
            if h.coverage < 0.4:
                continue
            strong = any(m in t for m in self.normative_strong)
            weak = any(m in t for m in self.normative)
            if not (strong or weak):
                continue
            key = (1 if strong else 0, h.coverage, -rank)
            if best_key is None or key > best_key:
                best, best_key = h, key
        return best

    # ------------------------------------------------------ 3. discrepancias
    def match_discrepancy(self, question: str):
        toks = set(tokens(question))
        sts = {stem(t) for t in toks}
        best, best_n = None, 0
        for item in self.discrepancies:
            groups = item["triggers_all"]
            if all(any(w in toks or stem(w) in sts for w in g) for g in groups) and len(groups) > best_n:
                best, best_n = item, len(groups)
        return best

    def current_info_context(self, question: str):
        toks = set(tokens(question))
        for ctx in self.current_context:
            if any(t in toks for t in ctx["triggers"]):
                return ctx
        return None

    # -------------------------------------------------- 4. validación de salida
    def unsafe_claim(self, text: str) -> bool:
        t = norm(text)
        for p in self.unsafe:
            for m in p.finditer(t):
                before = t[max(0, m.start() - 14):m.start()]
                if re.search(r"\b(no|nunca|jamas|ni)\s*$", before) or re.search(r"\bno\b", before[-6:]):
                    continue
                return True
        return False

    @staticmethod
    def _support(sentence_stems: set, passage_stems: set) -> float:
        if not sentence_stems:
            return 0.0
        hit = 0
        for s in sentence_stems:
            if s in passage_stems or (len(s) >= 5 and any(p.startswith(s[:5]) for p in passage_stems)):
                hit += 1
        return hit / len(sentence_stems)

    def validate(self, items: list[dict], passages: list[str], allowed_names: set | None = None) -> Validation:
        """Valida oración por oración; reasigna la cita al pasaje que mejor la respalda.

        `allowed_names`: nombres propios de contexto (p. ej. la estación actual) que pueden aparecer
        aunque no estén en el pasaje; igual cuentan para el respaldo léxico.
        """
        p_stems = [{stem(t) for t in tokens(p)} for p in passages]
        p_norm = [" " + norm(p) + " " for p in passages]
        p_nums = [set(re.sub(r"[.,]", "", n).lstrip("0") for n in re.findall(r"\d+(?:[.,]\d+)*", p)) for p in passages]
        out = Validation()
        for item in items:
            text = re.sub(r"\s+", " ", str(item.get("texto", ""))).strip()
            text = re.sub(r"\s*\[\d+\]\s*", " ", text).strip()
            text = LEAD_IN.sub("", text).strip()
            if text:
                text = text[0].upper() + text[1:]
            if len(text) < 12:
                out.rejected.append({"text": text, "reason": "oración vacía o demasiado corta"})
                continue
            if self.unsafe_claim(text):
                out.rejected.append({"text": text, "reason": "afirmación de seguridad o permiso no respaldada"})
                continue
            st = {s for s in content_stems(text) if s not in FILLER_STEMS}
            if not st:
                out.rejected.append({"text": text, "reason": "sin contenido verificable"})
                continue
            scores = [self._support(st, ps) for ps in p_stems]
            best = max(range(len(scores)), key=lambda i: scores[i]) if scores else 0
            if not scores or scores[best] < MIN_SUPPORT:
                out.rejected.append({"text": text, "reason": f"sin respaldo suficiente ({scores[best]:.0%})" if scores else "sin pasajes"})
                continue
            nums = {re.sub(r"[.,]", "", n).lstrip("0") for n in re.findall(r"\d+(?:[.,]\d+)*", text)}
            if nums and not nums <= p_nums[best]:
                alt = [i for i in range(len(passages)) if nums <= p_nums[i] and scores[i] >= 0.5]
                if not alt:
                    out.rejected.append({"text": text, "reason": "cifra que no aparece en el guion"})
                    continue
                best = alt[0]
            bad_name = None
            for name in PROPER.findall(text):
                n = norm(name)
                if allowed_names and n in allowed_names:
                    continue
                if not any(f" {n} " in pn or f" {n}" in pn for pn in p_norm):
                    bad_name = name
                    break
            if bad_name:
                out.rejected.append({"text": text, "reason": f"nombre no respaldado: {bad_name}"})
                continue
            out.kept.append({"text": text, "passage": best, "support": round(scores[best], 2),
                             "llm_cited": item.get("fragmento")})
        return out
