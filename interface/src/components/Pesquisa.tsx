import "../styles/pesquisa.css";

type Props = { searchInput: string; onChange: (value: string) => void; onSearch: () => void };
export function Pesquisa({ searchInput, onChange, onSearch }: Props) {
  return (
                <form className="search" role="search" onSubmit={(event) => {
                  event.preventDefault();
                  onSearch();
                }}>
                  <div>
                    <input id="result-search" aria-label="Pesquisar nos resultados" type="search" value={searchInput} onChange={(event) => onChange(event.target.value)} placeholder="Digite e pressione Enter" />
                    <button type="submit">Filtrar</button>
                  </div>
                </form>
  );
}
