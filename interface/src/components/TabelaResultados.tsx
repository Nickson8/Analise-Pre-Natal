import type { Row } from "../App";
import "../styles/tabela.css";

type Props = { table: Row[]; columns: string[]; current: number; formatar: (value: Row[string]) => string };
export function TabelaResultados({ table, columns, current, formatar }: Props) {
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
                                {formatar(r[k])}
                              </td>
                            ))}
                          </tr>
                        ))}
                    </tbody>
                  </table>
                </div>
  );
}
