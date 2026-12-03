import type { Row } from "../App";
import "../styles/tabela.css";

type Props = { detalhar?: (regiao: string) => void; table: Row[]; columns: string[]; current: number; formatar: (value: Row[string]) => string };
export function TabelaResultados({ table, columns, current, formatar, detalhar }: Props) {
  return (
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
                                {k === "Região" && detalhar ? <button title="Ver bairros desta região" onClick={() => detalhar(String(r[k]))}>{formatar(r[k])} ›</button> : formatar(r[k])}
                              </td>
                            ))}
                          </tr>
                        ))}
                    </tbody>
                  </table>
                </div>
  );
}
