"""Normalización de texto en español: minúsculas, sin tildes, tokens, raíces y números."""
from __future__ import annotations

import re
import unicodedata
from functools import lru_cache

import snowballstemmer

_STEMMER = snowballstemmer.stemmer("spanish")

STOPWORDS = set(
    """a al algo algun alguna algunas alguno algunos ante antes aqui asi aun aunque bajo bien cada casi
    como con contra cual cuales cualquier cuando cuanto cuantos cuantas de del desde donde dos e el ella ellas ello ellos
    en entre era eran es esa esas ese eso esos esta estaba estan estar este esto estos fue fueron ha han
    hasta hay la las le les lo los mas me mi mis mucho muchos muy nada ni no nos nosotros o os otra otras
    otro otros para pero poco por porque que quien quienes se sea segun ser si sido sin sobre son su sus
    tal tambien tan tanto te ti tiene tienen todo todos tu tus un una unas uno unos usted ustedes y ya yo
    del lo las cuyo cuya donde mientras tras via cual hacia pues entonces
    """.split()
)

# Palabras que aparecen en preguntas pero no aportan al tema buscado.
QUERY_NOISE = set(
    """puedo puede pueden podemos podria debo debe debemos deberia quiero queria quisiera saber conocer
    explica explicame explicar dime decir cuentame contar favor gustaria hola nevadia pregunta preguntar
    informacion acerca tema cosa cosas ver hacer hace pasa ocurre sucede aca alli ahi oye bueno vale
    papel cumple cumplen funcion sirve sirven importancia rol tiene tienen existe existen exactamente
    """.split()
)

_SPELLED_NUMBERS = {
    "uno": "1", "dos": "2", "tres": "3", "cuatro": "4", "cinco": "5", "seis": "6", "siete": "7",
    "ocho": "8", "nueve": "9", "diez": "10", "once": "11", "doce": "12", "quince": "15", "veinte": "20",
    "treinta": "30", "cuarenta": "40", "cincuenta": "50", "sesenta": "60", "setenta": "70",
    "ochenta": "80", "noventa": "90", "cien": "100", "ciento": "100", "mil": "1000",
}


def strip_accents(text: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFKD", text) if not unicodedata.combining(c))


def norm(text: str) -> str:
    """Minúsculas, sin tildes, solo letras/dígitos separados por espacio."""
    text = strip_accents(text.lower())
    text = re.sub(r"[^a-z0-9]+", " ", text)
    return text.strip()


def tokens(text: str) -> list[str]:
    return norm(text).split()


@lru_cache(maxsize=50_000)
def stem(word: str) -> str:
    return _STEMMER.stemWord(word)


def content_tokens(text: str, query: bool = False) -> list[str]:
    stop = STOPWORDS | QUERY_NOISE if query else STOPWORDS
    return [t for t in tokens(text) if t not in stop and len(t) > 2 and not t.isdigit()]


def content_stems(text: str, query: bool = False) -> list[str]:
    return [stem(t) for t in content_tokens(text, query=query)]


def stems_line(text: str) -> str:
    """Texto indexable: todas las raíces (sin stopwords) separadas por espacio."""
    return " ".join(stem(t) for t in tokens(text) if t not in STOPWORDS)


def numbers(text: str) -> set[str]:
    """Números normalizados a su secuencia de dígitos ("62.142" == "62,142" == "62142")."""
    found = {re.sub(r"[.,]", "", n) for n in re.findall(r"\d+(?:[.,]\d+)*", text)}
    for tok in tokens(text):
        if tok in _SPELLED_NUMBERS:
            found.add(_SPELLED_NUMBERS[tok])
    return {n.lstrip("0") or "0" for n in found}


_SENT_SPLIT = re.compile(r"(?<=[.!?;])\s+(?=[A-ZÁÉÍÓÚÑ¿¡“\"(0-9●•])")
# Encabezados tipo glosario o ficha: "... montaña Meteorización: Desintegración" -> corta antes de "Meteorización:"
_HEAD_SPLIT = re.compile(r"(?<=[a-záéíóúñ)”\"])\s+(?=(?:[A-ZÁÉÍÓÚÑ][a-záéíóúñ]+)(?:\s[a-záéíóúñ]+){0,2}:\s)")
_BULLETS = re.compile("\\s*[●•]\u200b?\\s*")


def sentences(text: str) -> list[str]:
    text = _BULLETS.sub(" ", text)
    parts = []
    for p in _SENT_SPLIT.split(text):
        parts.extend(x.strip() for x in _HEAD_SPLIT.split(p))
    return [p for p in parts if len(p) > 2]


def is_complete(sentence: str) -> bool:
    return bool(re.search(r"[.!?»”\")]\s*$", sentence))


def clean_spaces(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()
