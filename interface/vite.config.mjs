import { defineConfig, loadEnv } from "vite";
import pg from "pg";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const project = fileURLToPath(new URL("../", import.meta.url));
const queries = new Map(
  ["localidade", "evolucao", "idade", "planejamento", "praticas", "desempenho"].map((id) => [
    id,
    readFileSync(new URL("./sql/" + id + ".sql", import.meta.url), "utf8"),
  ]),
);
const consulta6 = readFileSync(new URL("../sql/consultas/consulta6_desempenho.sql", import.meta.url), "utf8").trim().replace(/;$/, "");
queries.set("desempenho", queries.get("desempenho").replace("-- SQL_CONSULTA_6", () => consulta6));
// A base usada no projeto tem corte em 12/05/2026.
const anoCorte = 2026;
const periods = ["mes", "bimestre", "quadrimestre", "ano"];
const local = { host: "127.0.0.1", port: 6001, strictPort: true };

export default defineConfig(({ mode }) => {
  const env = {
    ...loadEnv(mode, project, "PG_"),
    ...loadEnv(mode, project, "DW_"),
    ...process.env,
  };
  const pool = new pg.Pool({
    host: env.PG_HOST || "127.0.0.1",
    port: Number(env.PG_PORT || 5433),
    user: env.PG_USER || "dw_prenatal",
    password: env.PG_PASSWORD || "dw_prenatal",
    database: env.DW_DB || "dw",
    max: 4,
    connectionTimeoutMillis: 3000,
    options: "-c default_transaction_read_only=on -c statement_timeout=20000",
  });
  pool.on("error", (e) => console.error("Conexão ao DW:", e.code));
  function install(server) {
    server.httpServer?.once("close", () => pool.end());
    server.middlewares.use("/api", async (req, res) => {
      const send = (status, body) => {
        res.writeHead(status, {
          "Content-Type": "application/json; charset=utf-8",
          "Cache-Control": "no-store",
        });
        res.end(JSON.stringify(body));
      };
      if (req.method !== "GET") return send(405, { error: "Método inválido." });
      const url = new URL(req.url, "http://localhost");
      const id = url.pathname.slice(1);
      try {
        if (id === "periodos-desempenho") {
          const { rows } = await pool.query(`SELECT ano * 10 + quadrimestre AS periodo FROM (${consulta6}) q WHERE quadrimestre IS NOT NULL ORDER BY periodo`);
          return send(200, { anos: rows.map(r => r.periodo) });
        }
        if (id === "opcoes") {
          const { rows } = await pool.query(`SELECT
            (SELECT array_agg(DISTINCT d.ano ORDER BY d.ano) FROM dw.dim_data d JOIN dw.fato_acompanhamento a USING(datakey) WHERE d.ano <= $1) AS anos,
            (SELECT array_agg(DISTINCT d.ano ORDER BY d.ano) FROM dw.dim_data d JOIN dw.fato_procedimento p USING(datakey) WHERE d.ano <= $1) AS eventos,
            (SELECT array_agg(DISTINCT regiao ORDER BY regiao) FROM dw.dim_localidade_residencial WHERE cidade='São Carlos') AS regioes`, [anoCorte]);
          return send(200, rows[0]);
        }
        if (!queries.has(id))
          return send(404, { error: "Consulta desconhecida." });
        const p = url.searchParams,
          start = Number(p.get("inicio")),
          end = Number(p.get("fim"));
        const detail = p.get("nivel") ?? "regiao",
          period = p.get("periodo") ?? "mes",
          regions = p.getAll("regiao");
        if (
          ![start, end].every(
            (y) => Number.isInteger(y) && (id === "desempenho"
              ? y >= 19001 && y <= anoCorte * 10 + 2 && [1, 2, 3].includes(y % 10)
              : y >= 1900 && y <= anoCorte),
          ) ||
          start > end ||
          !["regiao", "bairro", "ano"].includes(detail) ||
          !periods.includes(period) ||
          regions.length > 100 ||
          regions.some((x) => x.length > 120)
        )
          return send(400, { error: "Revise os filtros selecionados." });
        const args = [start, end];
        if (id === "localidade") args.push(detail, detail === "bairro" ? p.get("regiaoDetalhe") : null);
        if (id === "evolucao") args.push(period);
        if (id === "idade") args.push(regions);
        const result = await pool.query(queries.get(id), args);
        send(200, { rows: result.rows });
      } catch (e) {
        console.error("Consulta ao DW:", e.code);
        const { host, port, database } = pool.options;
        const destino = `${host}:${port}`;
        const mensagens = {
          ECONNREFUSED: `O PostgreSQL recusou a conexão em ${destino}. Verifique se o serviço do DW está em execução e se PG_HOST e PG_PORT apontam para ele.`,
          ENOTFOUND: `O endereço ${host} não foi encontrado. Confira PG_HOST no .env da raiz do projeto.`,
          "3D000": `O PostgreSQL respondeu em ${destino}, mas o banco "${database}" não existe nessa instância. Confira DW_DB.`,
          "28P01": "O PostgreSQL recusou as credenciais. Confira PG_USER e PG_PASSWORD no .env da raiz do projeto.",
          "28000": "O PostgreSQL recusou o acesso deste usuário. Verifique a conta e a política de acesso do servidor.",
          "42501": "O usuário conectado precisa de permissão de leitura nas tabelas do DW.",
          "42P01": `As tabelas esperadas não foram encontradas no banco "${database}". Confira a carga do DW.`,
          "57014": "A consulta excedeu o tempo disponível. Reduza o período e tente novamente.",
        };
        send(503, {
          error: mensagens[e.code] || "O DW não retornou o resultado. Consulte o erro no terminal da interface.",
        });
      }
    });
  }
  return {
    server: local,
    preview: local,
    plugins: [
      {
        name: "consultas-dw",
        configureServer: install,
        configurePreviewServer: install,
      },
    ],
  };
});
