import "../styles/sql.css";

const tokens = /(--[^\n]*|\/\*[\s\S]*?\*\/|'(?:''|[^'])*'|"(?:""|[^"])*"|\b(?:round|avg|sum|count|nullif|coalesce|cardinality|to_char|date_trunc|min|max)(?=\s*\()|\b(?:SELECT|FROM|WHERE|JOIN|LEFT|RIGHT|FULL|INNER|OUTER|CROSS|ON|USING|AS|CASE|WHEN|THEN|ELSE|END|AND|OR|NOT|NULL|IS|IN|BETWEEN|GROUP|BY|ORDER|ASC|DESC|WITH|DISTINCT|FILTER|OVER|PARTITION|EXTRACT|INTERVAL|ANY|UNION|ALL|LIMIT|OFFSET)\b)/gi;
const palavraChave = /^(?:SELECT|FROM|WHERE|JOIN|LEFT|RIGHT|FULL|INNER|OUTER|CROSS|ON|USING|AS|CASE|WHEN|THEN|ELSE|END|AND|OR|NOT|NULL|IS|IN|BETWEEN|GROUP|BY|ORDER|ASC|DESC|WITH|DISTINCT|FILTER|OVER|PARTITION|EXTRACT|INTERVAL|ANY|UNION|ALL|LIMIT|OFFSET)$/i;

export function SqlDestacado({ consulta }: { consulta: string }) {
  return (
    <pre><code>{consulta.split(tokens).map((parte, indice) =>
      (parte.startsWith("\u0027") || parte.startsWith('"'))
        ? <span className="sql-string" key={indice}>{parte}</span>
        : /^(?:round|avg|sum|count|nullif|coalesce|cardinality|to_char|date_trunc|min|max)$/i.test(parte)
        ? <span className="sql-funcao" key={indice}>{parte}</span>
        : palavraChave.test(parte)
        ? <span className="sql-palavra-chave" key={indice}>{parte}</span>
        : parte
    )}</code></pre>
  );
}