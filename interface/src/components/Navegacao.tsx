import { consultas } from "../consultas";
import "../styles/navegacao.css";

type Props = { index: number; onChange: (index: number) => void };
export function Navegacao({ index, onChange }: Props) {
  return (
      <aside>
        <div className="sidehead">Consultas analíticas</div>
        <nav aria-label="Consultas">
          {consultas.map((c, i) => (
            <button
              key={c[0]}
              aria-current={i === index ? "page" : undefined}
              onClick={() => onChange(i)}
            >
              <span>{c[1]}</span>
            </button>
          ))}
        </nav>
        <div className="source">Pré-natal · São Carlos</div>
      </aside>
  );
}
