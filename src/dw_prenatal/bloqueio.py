"""Bloqueio de colunas de identificação pessoal, comum ao esus-query e ao staging-extract.

O bloqueio é por nome de coluna e não tem opção para desligar (ADR 0009).
"""

from __future__ import annotations

BLOCKED_EXACT = frozenset({
    "no_cidadao", "no_social", "no_mae", "no_pai",
    "nu_cpf", "nu_cns",
    "ds_logradouro", "nu_numero", "ds_complemento",
    "nu_telefone_celular", "nu_telefone_residencial", "nu_telefone_contato",
    "ds_email",
})
BLOCKED_SUBSTRINGS = ("cpf", "cns", "nome", "telefone", "email", "logradouro")


class BlockedColumnError(Exception):
    pass


def blocked_columns(names: list[str]) -> list[str]:
    out = []
    for name in names:
        n = name.lower()
        if n in BLOCKED_EXACT or any(s in n for s in BLOCKED_SUBSTRINGS):
            out.append(name)
    return out


def check(names: list[str]) -> None:
    """Levanta BlockedColumnError se alguma coluna for de identificação pessoal."""
    bad = blocked_columns(names)
    if bad:
        raise BlockedColumnError(", ".join(bad))
