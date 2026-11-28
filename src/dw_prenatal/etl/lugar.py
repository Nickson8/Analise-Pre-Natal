"""Nomes de lugar do E-SUS (no_localidade, no_uf, no_pais_portugues), que vêm em maiúsculas.

Especificação do ETL, fim da seção 3: primeira letra de cada palavra em maiúscula e
"da", "de", "do", "das", "dos" e "e" em minúsculas ("SÃO CARLOS" → "São Carlos").
Usado em Localidade Residencial (cidade/estado/pais) e em Unidade (cidadeUnidade...).
"""

from __future__ import annotations

import re

from pyspark.sql import Column
from pyspark.sql import functions as F
from pyspark.sql.types import StringType

MINUSCULAS = frozenset({"da", "de", "do", "das", "dos", "e"})


def _palavra(p: str, primeira: bool) -> str:
    p = p.lower()
    if p in MINUSCULAS and not primeira:
        return p
    # Maiúscula também depois de hífen e apóstrofo: "MOJI-MIRIM" → "Moji-Mirim", "D'OESTE" → "D'Oeste".
    return re.sub(r"(^|[-'’])(\w)", lambda m: m.group(1) + m.group(2).upper(), p)


def formatar(nome: str | None) -> str | None:
    if nome is None:
        return None
    palavras = nome.split()
    return " ".join(_palavra(p, i == 0) for i, p in enumerate(palavras)) or None


_formatar_udf = F.udf(formatar, StringType())


def nome_de_lugar(coluna: Column | str) -> Column:
    """Coluna Spark com o nome formatado. Nulo e vazio continuam nulos."""
    return _formatar_udf(F.col(coluna) if isinstance(coluna, str) else coluna)
