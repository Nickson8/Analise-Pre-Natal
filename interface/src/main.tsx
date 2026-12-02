import { useEffect, useMemo, useState } from "react";
import { createRoot } from "react-dom/client";
import "./style.css";

const consultas = [
  [
    "localidade",
    "Acompanhamento por localidade",
    "Onde se concentram os acompanhamentos e as gestações de alto risco?",
    "Gestações",
  ],
  [
    "evolucao",
    "Evolução dos procedimentos",
    "Como o volume de atendimentos e de primeiras consultas varia ao longo do tempo?",
    "Primeiras consultas",
  ],
  [
    "idade",
    "Cuidados por faixa etária",
    "Como variam a testagem, a saúde bucal e o risco entre as faixas etárias?",
    "Pontuação média",
  ],
  [
    "planejamento",
    "Planejamento da gravidez",
    "Como a proporção de gestações não planejadas varia por região, escolaridade e idade?",
    "Não planejadas (%)",
  ],
  [
    "praticas",
    "Procedimentos e boas práticas",
    "Como o volume de procedimentos por gestação se relaciona ao cumprimento das práticas?",
    "Procedimentos por gestação",
  ],
];
type Row = Record<string, string | number | null>;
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
function App() {
  const [index, select] = useState(0),
    [retry, refresh] = useState(0);
  const [id, title, question, defaultMetric] = consultas[index];
  const [options, setOptions] = useState<Options | null>(null),
    [offline, setOffline] = useState("");
  const [start, setStart] = useState(""),
    [end, setEnd] = useState(""),
    [level, setLevel] = useState("regiao"),
    [period, setPeriod] = useState("mes");
  const [regions, setRegions] = useState<string[]>([]),
    [axis, setAxis] = useState("Faixa etária");
  const [rows, setRows] = useState<Row[]>([]),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false);
  const [tab, setTab] = useState("Tabela"),
    [metric, setMetric] = useState(""),
    [page, setPage] = useState(0);
  const years = (id === "evolucao" ? options?.eventos : options?.anos) ?? [];
  const s = start || String(years[0] ?? ""),
    e = end || String(years.at(-1) ?? "");
  useEffect(() => {
    const controller = new AbortController();
    setOffline("");
    setOptions(null);
    api<Options>("opcoes", controller.signal)
      .then(setOptions)
      .catch((err) => {
        if (!controller.signal.aborted) setOffline(err.message);
      });
    return () => controller.abort();
  }, [retry]);
  useEffect(() => {
    const controller = new AbortController();
    setRows([]);
    setPage(0);
    setError("");
    setBusy(false);
    if (!options || !s || !e) return;
    setBusy(true);
    const params = new URLSearchParams({
      inicio: s,
      fim: e,
      nivel: level,
      periodo: period,
    });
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
  }, [options, id, s, e, level, period, regions]);
  const table = useMemo(
    () => (id === "planejamento" ? pivot(rows, axis) : rows),
    [rows, id, axis],
  );
  const columns = Object.keys(table[0] ?? {}).filter(
    (k) => !(id === "localidade" && level === "regiao" && k === "Bairro"),
  );
  const numbers = Object.keys(rows[0] ?? {}).filter((k) =>
    rows.some((r) => typeof r[k] === "number"),
  );
  const measure = numbers.includes(metric)
    ? metric
    : numbers.includes(defaultMetric)
      ? defaultMetric
      : numbers[0];
  const labels = (r: Row) =>
    Object.values(r)
      .filter((v) => typeof v === "string")
      .join(" · ");
  const chart = rows.filter((r) => typeof r[measure] === "number");
  const max = Math.max(1, ...chart.map((r) => Number(r[measure])));
  const display = tab === "Gráfico" ? chart : table;
  const last = Math.max(0, Math.ceil(display.length / 15) - 1),
    current = Math.min(page, last);
  const change = (i: number) => {
    select(i);
    setStart("");
    setEnd("");
    setPage(0);
    setRows([]);
    setMetric("");
  };
  return (
    <div className="layout">
      <aside>
        <div className="sidehead">Consultas analíticas</div>
        <nav aria-label="Consultas">
          {consultas.map((c, i) => (
            <button
              key={c[0]}
              aria-current={i === index ? "page" : undefined}
              onClick={() => change(i)}
            >
              <span>{c[1]}</span>
            </button>
          ))}
        </nav>
        <div className="source">Pré-natal · São Carlos</div>
      </aside>
      <main>
        <header>
          <h1>{title}</h1>
          <p>{question}</p>
        </header>
        <section className="filters" aria-label="Filtros">
          <label>
            Ano inicial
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
                <option key={y}>{y}</option>
              ))}
            </select>
          </label>
          <label>
            Ano final
            <select
              value={e}
              disabled={!years.length}
              onChange={(ev) => setEnd(ev.target.value)}
            >
              {!years.length && <option>—</option>}
              {years
                .filter((y) => y >= +s)
                .map((y) => (
                  <option key={y}>{y}</option>
                ))}
            </select>
          </label>
          {id === "localidade" && (
            <label>
              Detalhar por
              <select value={level} onChange={(e) => setLevel(e.target.value)}>
                <option value="regiao">Região</option>
                <option value="bairro">Região e bairro</option>
              </select>
            </label>
          )}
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
              <summary>Regiões · {regions.length || "Todas"}</summary>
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
            <h2>Resultados</h2>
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
            <pre>{sql["../sql/" + id + ".sql"]}</pre>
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
          ) : !rows.length ? (
            <p className="empty">Nenhum registro para este recorte.</p>
          ) : (
            <>
              {tab === "Tabela" ? (
                <div className="scroll">
                  <table>
                    <thead>
                      <tr>
                        {columns.map((k) => (
                          <th key={k}>{k}</th>
                        ))}
                      </tr>
                    </thead>
                    <tbody>
                      {table
                        .slice(current * 15, current * 15 + 15)
                        .map((r, i) => (
                          <tr key={i}>
                            {columns.map((k) => (
                              <td
                                key={k}
                                className={
                                  typeof r[k] === "number" ? "num" : ""
                                }
                              >
                                {show(r[k])}
                              </td>
                            ))}
                          </tr>
                        ))}
                    </tbody>
                  </table>
                </div>
              ) : (
                <>
                  <label className="measure">
                    Medida
                    <select
                      value={measure}
                      onChange={(ev) => {
                        setMetric(ev.target.value);
                        setPage(0);
                      }}
                    >
                      {numbers.map((n) => (
                        <option key={n}>{n}</option>
                      ))}
                    </select>
                  </label>
                  <div className="bars">
                    {chart
                      .slice(current * 15, current * 15 + 15)
                      .map((r, i) => (
                        <div className="bar" key={i}>
                          <span>{labels(r)}</span>
                          <div>
                            <i
                              style={{
                                width: (100 * Number(r[measure])) / max + "%",
                              }}
                            />
                          </div>
                          <b>{show(r[measure])}</b>
                        </div>
                      ))}
                  </div>
                </>
              )}
              <footer>
                <span>
                  {display.length}{" "}
                  {display.length === 1 ? "registro" : "registros"}
                </span>
                {last > 0 && (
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
createRoot(document.getElementById("root")!).render(<App />);
