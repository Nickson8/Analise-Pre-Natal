"""cnes-recorte: baixa do FTP do DATASUS só o recorte de São Carlos-SP de uma competência do CNES.

Lê o diretório central do ZIP BASE_DE_DADOS_CNES_<AAAAMM>.ZIP por range request e extrai só dois membros:
tbEstabelecimento (filtrado por CO_MUNICIPIO_GESTOR = 354890 e reduzido às colunas de COLUNAS) e tbTipoUnidade (inteiro). Grava em UTF-8.
Baixa cerca de 90 MB, em vez dos ~720 MB do ZIP. Se já houver a base descompactada (BASE_DE_DADOS_CNES_<AAAAMM>/),
use --local para ler os dois arquivos dela (ISO-8859-1) em vez do FTP. Sem --local, se data/cnes/raw/<AAAAMM>/
existir, ela é usada; senão, baixa do FTP (requer curl). Uso:

    uv run cnes-recorte                                   # 202609 em data/cnes
    uv run cnes-recorte 202609 data/cnes --ftp            # força o download
    uv run cnes-recorte 202609 data/cnes --local data/cnes/raw/202609

Saída: estabelecimentos-354890-<AAAAMM>.csv e tipos-unidade-<AAAAMM>.csv (UTF-8, ';', campos entre aspas).
"""

import argparse
import csv
import io
import os
import struct
import subprocess
import zlib

MUNICIPIO = "354890"  # São Carlos-SP no padrão DATASUS (não confundir com São Carlos-SC, 421600)
# Só as colunas que o DW usa: o arquivo bruto também traz CPF, telefone e e-mail, que não entram no recorte.
COLUNAS = ["CO_CNES", "NO_FANTASIA", "TP_UNIDADE", "CO_CEP", "NO_LOGRADOURO", "NU_ENDERECO", "NO_BAIRRO",
           "CO_MUNICIPIO_GESTOR", "CO_MOTIVO_DESAB"]


def grava(out: str, nome: str, texto: str, so_sao_carlos: bool) -> None:
    linhas = list(csv.reader(io.StringIO(texto), delimiter=";"))
    cab, corpo = linhas[0], linhas[1:]
    if so_sao_carlos:
        col = cab.index("CO_MUNICIPIO_GESTOR")
        idx = [cab.index(c) for c in COLUNAS]
        cab, corpo = COLUNAS, [[l[i] for i in idx] for l in corpo if l[col] == MUNICIPIO]
    with open(os.path.join(out, nome), "w", encoding="utf-8", newline="") as fh:
        w = csv.writer(fh, delimiter=";", quoting=csv.QUOTE_ALL)
        w.writerow(cab)
        w.writerows(corpo)
    print(f"{nome}: {len(corpo)} linhas")


def local(comp: str, out: str, base: str) -> None:
    for membro, nome, filtra in ((f"tbTipoUnidade{comp}.csv", f"tipos-unidade-{comp}.csv", False),
                                 (f"tbEstabelecimento{comp}.csv", f"estabelecimentos-{MUNICIPIO}-{comp}.csv", True)):
        with open(os.path.join(base, membro), encoding="latin1") as fh:
            grava(out, nome, fh.read(), filtra)


def baixa(comp: str, out: str) -> None:
    url = f"ftp://ftp.datasus.gov.br/cnes/BASE_DE_DADOS_CNES_{comp}.ZIP"

    def rng(a: int, b: int) -> bytes:
        cmd = ["curl", "-s", "--max-time", "900", "-r", f"{a}-{b}", url]
        return subprocess.run(cmd, capture_output=True, check=True).stdout

    head = subprocess.run(["curl", "-sI", url], capture_output=True, text=True, check=True).stdout
    size = int(next(l for l in head.splitlines() if l.lower().startswith("content-length")).split()[1])
    tail_start = size - 300_000
    tail = rng(tail_start, size - 1)
    eocd = tail.rfind(b"PK\x05\x06")
    cd_size, cd_off = struct.unpack("<II", tail[eocd + 12 : eocd + 20])
    cd = tail[cd_off - tail_start :][:cd_size] if cd_off >= tail_start else rng(cd_off, cd_off + cd_size - 1)

    members, i = {}, 0
    while cd[i : i + 4] == b"PK\x01\x02":
        csize = struct.unpack("<I", cd[i + 20 : i + 24])[0]
        n, e, c = struct.unpack("<HHH", cd[i + 28 : i + 34])
        off = struct.unpack("<I", cd[i + 42 : i + 46])[0]
        members[cd[i + 46 : i + 46 + n].decode("latin1")] = (off, csize)
        i += 46 + n + e + c

    def extrai(prefixo: str, nome: str, so_sao_carlos: bool) -> None:
        name = next(k for k in members if k.startswith(prefixo))
        off, csize = members[name]
        blob = rng(off, off + 30 + 1024 + csize)
        n, e = struct.unpack("<HH", blob[26:30])
        texto = zlib.decompressobj(-15).decompress(blob[30 + n + e : 30 + n + e + csize]).decode("latin1")
        grava(out, nome, texto, so_sao_carlos)

    print(f"{url}: {size} bytes")
    extrai("tbTipoUnidade", f"tipos-unidade-{comp}.csv", False)
    extrai("tbEstabelecimento", f"estabelecimentos-{MUNICIPIO}-{comp}.csv", True)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="cnes-recorte", description=__doc__.splitlines()[0])
    ap.add_argument("competencia", nargs="?", default="202609", help="AAAAMM (padrão: 202609)")
    ap.add_argument("saida", nargs="?", default="data/cnes", help="diretório de saída (padrão: data/cnes)")
    fonte = ap.add_mutually_exclusive_group()
    fonte.add_argument("--local", metavar="DIR", help="base descompactada (padrão: data/cnes/raw/<AAAAMM>, se existir)")
    fonte.add_argument("--ftp", action="store_true", help="baixa do FTP mesmo havendo base local")
    args = ap.parse_args(argv)

    os.makedirs(args.saida, exist_ok=True)
    base = args.local or os.path.join("data", "cnes", "raw", args.competencia)
    if not args.ftp and (args.local or os.path.isdir(base)):
        local(args.competencia, args.saida, base)
    else:
        baixa(args.competencia, args.saida)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
