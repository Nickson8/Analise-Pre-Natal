"""staging-dump / staging-restore: pg_dump -Fc do banco staging e restauração (ADR 0009). Stubs."""

from __future__ import annotations

import sys


def dump() -> int:
    print("staging-dump: ainda não implementado", file=sys.stderr)
    return 2


def restore() -> int:
    print("staging-restore: ainda não implementado", file=sys.stderr)
    return 2
