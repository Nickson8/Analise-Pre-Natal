import { Graficos } from "./components/Graficos";
import consulta6 from "../../sql/consultas/consulta6_desempenho.sql?raw";
import { useEffect, useMemo, useState } from "react";
import "./styles/global.css";
import { consultas } from "./consultas";
import { Navegacao } from "./components/Navegacao";
import { Pesquisa } from "./components/Pesquisa";
import { SqlDestacado } from "./components/SqlDestacado";
import { TabelaResultados } from "./components/TabelaResultados";

export type Row = Record<string, string | number | null>;
type Options = {
  anos: number[] | null;
  eventos: number[] | null;
  regioes: string[] | null;
};
const fmt = new Intl.NumberFormat("pt-BR", { maximumFractionDigits: 2 });
const sql = import.meta.glob<string>("../sql/*.sql", {
  query: "?raw",
  import: "default",
  eager: true,
});
const show = (v: Row[string]) =>
  typeof v === "number" ? fmt.format(v) : (v ?? "—");
async function api<T>(path: string, signal: AbortSignal): Promise<T> {
  const res = await fetch("/api/" + path, { signal });
  const data = await res.json();
  if (!res.ok) throw new Error(data.error);
  return data;
}
function pivot(rows: Row[], axis: string): Row[] {
  const groups = ["Região", "Escolaridade", "Faixa etária"].filter(
    (k) => k !== axis,
  );
  const values = [...new Set(rows.map((r) => String(r[axis])))].sort((a, b) =>
    a.localeCompare(b, "pt-BR"),
  );
  const cells = new Map<string, Row>();
  for (const row of rows) {
    const key = JSON.stringify(groups.map((k) => row[k]));
    if (!cells.has(key))
      cells.set(
        key,
        Object.fromEntries([
          ...groups.map((k) => [k, row[k]]),
          ...values.map((v) => [v, null]),
        ]),
      );
    cells.get(key)![String(row[axis])] = row["Não planejadas (%)"];
  }
  return [...cells.values()];
}
export default function App() {
  const [index, select] = useState(0),
    [retry, refresh] = useState(0);
  const [id, title, question] = consultas[index];
  const [options, setOptions] = useState<Options | null>(null),
    [offline, setOffline] = useState("");
  const [start, setStart] = useState(""),
    [end, setEnd] = useState(""),
    [level, setLevel] = useState("regiao"),
    [period, setPeriod] = useState("mes");
  const [regiaoDetalhe, setRegiaoDetalhe] = useState("");
  const [regions, setRegions] = useState<string[]>([]),
    [axis, setAxis] = useState("Faixa etária");
  const [rows, setRows] = useState<Row[]>([]),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false);
  const [tab, setTab] = useState("Tabela"),
    [page, setPage] = useState(0);
  const [searchInput, setSearchInput] = useState("");
  const [search, setSearch] = useState("");
  const quadrimestral = id === "desempenho";
  const rotulo = (v: number) => quadrimestral ? `${Math.floor(v / 10)} · Quadrimestre ${v % 10}` : String(v);
  const years = (id === "evolucao" ? options?.eventos : options?.anos)?.filter(y => quadrimestral || y >= 2022) ?? [];
  const s = start || String(years[0] ?? ""),
    e = end || String(["localidade", "idade", "planejamento"].includes(id) && years.includes(2025) ? 2025 : years.at(-1) ?? "");
  useEffect(() => {
    const controller = new AbortController();
    setOffline("");
    setOptions(null);
    api<Options>(quadrimestral ? "periodos-desempenho" : "opcoes", controller.signal)
      .then(setOptions)
      .catch((err) => {
        if (!controller.signal.aborted) setOffline(err.message);
      });
    return () => controller.abort();
  }, [retry, quadrimestral]);
  useEffect(() => {
    const controller = new AbortController();
    setRows([]);
    setPage(0);
    setError("");
    setBusy(false);
    if (!options || !s || !e || (id === "localidade" && level === "bairro" && !regiaoDetalhe)) return;
    setBusy(true);
    const params = new URLSearchParams({
      inicio: s,
      fim: e,
      nivel: level,
      periodo: period,
    });
    if (id === "localidade" && regiaoDetalhe) params.set("regiaoDetalhe", regiaoDetalhe);
    regions.forEach((x) => params.append("regiao", x));
    api<{ rows: Row[] }>(id + "?" + params, controller.signal)
      .then((data) => {
        if (!controller.signal.aborted) setRows(data.rows);
      })
      .catch((err) => {
        if (!controller.signal.aborted) setError(err.message);
      })
      .finally(() => {
        if (!controller.signal.aborted) setBusy(false);
      });
    return () => controller.abort();
  }, [options, id, s, e, level, period, regions, regiaoDetalhe]);
  const detalhar = id === "localidade" && level === "regiao" ? (regiao: string) => {
    setRegiaoDetalhe(regiao);
    setLevel("bairro");
    setSearchInput("");
    setSearch("");
    setPage(0);
  } : undefined;
  const filteredRows = useMemo(() => {
    const term = search.trim().toLocaleLowerCase("pt-BR");
    return term ? rows.filter((row) => Object.values(row).some(
      (value) => typeof value === "string" && value.toLocaleLowerCase("pt-BR").includes(term),
    )) : rows;
  }, [rows, search]);
  const table = useMemo(
    () => (id === "planejamento" ? pivot(filteredRows, axis) : filteredRows),
    [filteredRows, id, axis],
  );
  const columns = Object.keys(table[0] ?? {}).filter(
    (k) => !(id === "localidade" && level === "regiao" && k === "Bairro") && !(id === "localidade" && level !== "ano" && k === "Ano") && !(level === "ano" && k === "Bairro"),
  );
  const display = table;
  const last = Math.max(0, Math.ceil(display.length / 15) - 1),
    current = Math.min(page, last);
  const change = (i: number) => {
    select(i);
    setRegiaoDetalhe("");
    setStart("");
    setEnd("");
    setPage(0);
    setRows([]);
    setSearchInput("");
    setSearch("");
  };
  return (
    <div className="layout">
      <Navegacao index={index} onChange={change} />
      <main>
        <header>
          <h1>{title}</h1>
          <p>{question}</p>
        </header>
        <section className="filters" aria-label="Filtros">
          <label>
            {quadrimestral ? "Quadrimestre inicial" : "Ano inicial"}
            <select
              value={s}
              disabled={!years.length}
              onChange={(ev) => {
                setStart(ev.target.value);
                if (+ev.target.value > +e) setEnd(ev.target.value);
              }}
            >
              {!years.length && <option>—</option>}
              {years.map((y) => (
                <option key={y} value={y}>{rotulo(y)}</option>
              ))}
            </select>
          </label>
          <label>
            {quadrimestral ? "Quadrimestre final" : "Ano final"}
            <select
              value={e}
              disabled={!years.length}
              onChange={(ev) => setEnd(ev.target.value)}
            >
              {!years.length && <option>—</option>}
              {years
                .filter((y) => y >= +s)
                .map((y) => (
                  <option key={y} value={y}>{rotulo(y)}</option>
                ))}
            </select>
          </label>
          {id === "localidade" && (
            <label>
              Detalhar por
              <select value={level} onChange={(e) => { setRegiaoDetalhe(""); setLevel(e.target.value); }}>
                <option value="regiao">Região</option>
                <option value="ano">Região e ano</option>
                <option value="bairro">Bairros de uma região</option>
              </select>
            </label>
          )}
          {id === "localidade" && level === "bairro" && <>
            <label>Região de residência
              <select value={regiaoDetalhe} onChange={e => { setRegiaoDetalhe(e.target.value); setSearch(""); setSearchInput(""); }}>
                <option value="">Selecione uma região</option>
                {options?.regioes?.map(regiao => <option key={regiao}>{regiao}</option>)}
              </select>
            </label>
            <button onClick={() => { setRegiaoDetalhe(""); setLevel("regiao"); setSearch(""); setSearchInput(""); }}>Voltar às regiões</button>
          </>}
          {id === "evolucao" && (
            <label>
              Período
              <select
                value={period}
                onChange={(e) => setPeriod(e.target.value)}
              >
                {[
                  ["mes", "Mês"],
                  ["bimestre", "Bimestre"],
                  ["quadrimestre", "Quadrimestre"],
                  ["ano", "Ano"],
                ].map(([v, l]) => (
                  <option key={v} value={v}>
                    {l}
                  </option>
                ))}
              </select>
            </label>
          )}
          {id === "idade" && (
            <details>
              <summary>Regiões · {regions.length || "3 de menor pontuação"}</summary>
              <div className="checks">
                {options?.regioes?.map((x) => (
                  <label key={x}>
                    <input
                      type="checkbox"
                      checked={regions.includes(x)}
                      onChange={(ev) =>
                        setRegions(
                          ev.target.checked
                            ? [...regions, x]
                            : regions.filter((v) => v !== x),
                        )
                      }
                    />
                    {x}
                  </label>
                ))}
              </div>
            </details>
          )}
          {id === "planejamento" && (
            <label>
              Colunas da tabela
              <select
                value={axis}
                onChange={(ev) => {
                  setAxis(ev.target.value);
                  setPage(0);
                }}
              >
                {["Faixa etária", "Região", "Escolaridade"].map((x) => (
                  <option key={x}>{x}</option>
                ))}
              </select>
            </label>
          )}
        </section>
        <section className="result">
          <div className="tools">
            <div className="tools-title">
              <h2>Resultados</h2>
              {tab !== "SQL" && (
                <Pesquisa searchInput={searchInput} onChange={setSearchInput} onSearch={() => { setSearch(searchInput); setPage(0); }} />
              )}
            </div>
            <div className="tabs">
              {["Tabela", "Gráfico", "SQL"].map((x) => (
                <button
                  key={x}
                  aria-pressed={tab === x}
                  onClick={() => {
                    setTab(x);
                    setPage(0);
                  }}
                >
                  {x}
                </button>
              ))}
            </div>
          </div>
          {tab === "SQL" ? (
            <SqlDestacado consulta={sql["../sql/" + id + ".sql"].replace("-- SQL_CONSULTA_6", () => consulta6.trim().replace(/;$/, ""))} />
          ) : offline || error ? (
            <div role="alert" className="empty">
              <strong>Não foi possível carregar os dados</strong>
              <p>{offline || error}</p>
              <button onClick={() => refresh(retry + 1)}>
                Tentar novamente
              </button>
            </div>
          ) : !options || busy ? (
            <p role="status" className="empty">
              Consultando o banco…
            </p>
          ) : id === "localidade" && level === "bairro" && !regiaoDetalhe ? (
            <p className="empty">Selecione uma região para ver seus bairros.</p>
          ) : !rows.length ? (
            <p className="empty">Nenhum registro para este recorte.</p>
          ) : (
            <>
              {tab === "Tabela" ? (
                <TabelaResultados table={table} columns={columns} current={current} formatar={show} detalhar={detalhar} />
              ) : (
                <Graficos id={id} rows={filteredRows} table={table} axis={axis} level={level} periodo={period} detalhar={detalhar} />
              )}
              <footer>
                <span>
                  {display.length}{" "}
                  {display.length === 1 ? "registro" : "registros"}
                </span>
                {tab === "Tabela" && last > 0 && (
                  <div>
                    <button
                      disabled={!current}
                      onClick={() => setPage(current - 1)}
                    >
                      Anterior
                    </button>{" "}
                    {current + 1} / {last + 1}{" "}
                    <button
                      disabled={current === last}
                      onClick={() => setPage(current + 1)}
                    >
                      Próxima
                    </button>
                  </div>
                )}
              </footer>
            </>
          )}
        </section>
      </main>
    </div>
  );
}
