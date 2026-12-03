import { useEffect, useRef } from "react";
import { init, use, type EChartsCoreOption } from "echarts/core";
import { BarChart, LineChart, HeatmapChart, ScatterChart } from "echarts/charts";
import { GridComponent, TooltipComponent, LegendComponent, VisualMapComponent, DataZoomComponent, AriaComponent } from "echarts/components";
import { CanvasRenderer } from "echarts/renderers";
import type { Row } from "../App";
import "../styles/graficos.css";

use([BarChart, LineChart, HeatmapChart, ScatterChart, GridComponent, TooltipComponent,
  LegendComponent, VisualMapComponent, DataZoomComponent, AriaComponent, CanvasRenderer]);

const cores = ["#4f46e5", "#bd387b", "#25836a", "#ae7100", "#7854aa"];
const praticas = ["A (%)", "B (%)", "G (%)", "H (%)", "K (%)"];

function Painel({ titulo, opcoes, altura = 350, aoClicar }: { titulo: string; opcoes: EChartsCoreOption; altura?: number; aoClicar?: (nome: string) => void }) {
  const elemento = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const grafico = init(elemento.current!, undefined, {locale: "EN"});
    grafico.setOption({color: cores, aria: {enabled: true}, ...opcoes});
    if (aoClicar) grafico.on("click", evento => aoClicar(evento.name));
    const tamanho = new ResizeObserver(() => grafico.resize());
    tamanho.observe(elemento.current!);
    return () => { tamanho.disconnect(); grafico.dispose(); };
  }, [opcoes, aoClicar]);
  return <section className="painel-grafico"><h3>{titulo}</h3><div ref={elemento} style={{height: altura}} /></section>;
}

type Props = {detalhar?: (regiao: string) => void; id: string; rows: Row[]; table: Row[]; axis: string; level: string; periodo: string};
export function Graficos({id, rows, table, axis, level, periodo, detalhar}: Props) {
  if (!rows.length) return <p className="empty">Nenhum resultado para a pesquisa.</p>;
  const rotulos = rows.map(r => Object.values(r).filter(v => typeof v === "string").join(" · "));
  function series(titulo: string, campos: string[], tipo: "line" | "bar", max?: number, dados = rows, categorias = rotulos) {
    if (id === "localidade" && level === "bairro") {
      return <Painel titulo={titulo} altura={Math.max(260, 95 + dados.length * 44)} opcoes={{
        tooltip: {trigger: "axis", confine: true}, legend: {type: "scroll", top: 0},
        grid: {top: 50, bottom: 12, left: 8, right: 28, containLabel: true},
        xAxis: {type: "value", min: 0, max},
        yAxis: {type: "category", inverse: true, data: dados.map(r => r.Bairro),
          axisLabel: {interval: 0, rotate: 0, hideOverlap: false}},
        series: campos.map(name => ({name, type: "bar", barMaxWidth: 14, data: dados.map(r => r[name])}))
      }} />;
    }
    const evolucao = id === "evolucao";
    const zoom = categorias.length > 14 || (evolucao && categorias.length > 1);
    return <Painel titulo={titulo} aoClicar={detalhar} opcoes={{
      tooltip: {trigger: "axis", confine: true}, legend: {type: "scroll", top: 0},
      grid: {top: 55, bottom: zoom ? 85 : 55, left: 62, right: 25},
      xAxis: {type: "category", data: categorias, axisLabel: {hideOverlap: true, width: 115, overflow: "truncate"}},
      yAxis: {type: "value", min: 0, max},
      dataZoom: zoom ? [{type: "slider", startValue: 0, endValue: evolucao ? categorias.length - 1 : 13, bottom: 8}] : [],
      series: campos.map(name => ({name, type: tipo, data: dados.map(r => r[name] ?? null), barMaxWidth: 44}))
    }} />;
  }
  if (id === "planejamento") {
    const dims = ["Região", "Escolaridade", "Faixa etária"].filter(k => k !== axis);
    const xs = Object.keys(table[0]).filter(k => !dims.includes(k));
    const ys = table.map(r => dims.map(k => r[k]).join(" · "));
    const cells = table.flatMap((r,y) => xs.flatMap((k,x) => typeof r[k] === "number" ? [[x,y,r[k]]] : []));
    return <Painel titulo="Gravidezes não planejadas (%)" altura={Math.max(320, 150+ys.length*25)} opcoes={{
      tooltip:{position:"top", formatter:(p:{value:number[]}) => [ys[p.value[1]],xs[p.value[0]],p.value[2]+"%"].join(" · "), renderMode:"richText"},
      grid:{left:12,right:18,top:50,bottom:55,containLabel:true},
      xAxis:{type:"category",position:"top",data:xs,axisLabel:{hideOverlap:true}}, yAxis:{type:"category",data:ys,inverse:true},
      visualMap:{min:0,max:100,orient:"horizontal",left:"center",bottom:0,inRange:{color:["#f1efff","#aba5f5","#5042aa"]}},
      series:[{type:"heatmap",data:cells,label:{show:true,formatter:(p:{value:number[]})=>String(p.value[2])}}]
    }} />;
  }
  if (id === "evolucao") {
    const unidade = periodo === "mes" ? "mês" : periodo;
    const periodos = rows.map(row => {
      const [ano, mes] = String(row["Início do período"]).split("-").map(Number);
      if (periodo === "ano") return String(ano);
      if (periodo === "mes") {
        return new Intl.DateTimeFormat("pt-BR", {month: "short", year: "numeric"}).format(new Date(ano, mes - 1, 1));
      }
      const meses = periodo === "bimestre" ? 2 : 4;
      return `${Math.ceil(mes / meses)}º ${unidade} · ${ano}`;
    });
    return <>
      {series(`Procedimentos por ${unidade}`, ["Total de procedimentos", "Consultas", "Testes rápidos", "Exames laboratoriais", "Saúde bucal"],
        "line", undefined, rows, periodos)}
      {series(`Primeiras consultas por ${unidade}`, ["Primeiras consultas"], "bar", undefined, rows, periodos)}
    </>;
  }
  if (id === "desempenho") return <>{series("Desempenho Gestacional parcial",["Pontuação média"],"line",46)}{series("Gestações ativas no período",["Gestações"],"bar")}</>;
  if (id === "localidade" && level === "ano") {
    const anos = [...new Set(rows.map(r=>String(r.Ano)))].sort();
    const regioes = [...new Set(rows.map(r=>String(r.Região)))];
    const dados = anos.map(ano=>Object.fromEntries(rows.filter(r=>r.Ano===ano).map(r=>[String(r.Região),r.Gestações])));
    return series("Acompanhamentos por região e ano", regioes, "line", undefined, dados, anos);
  }
  if (id === "localidade") return <>{detalhar && <p>Clique na barra de uma região para ver seus bairros.</p>}{series("Acompanhamentos e alto risco",["Gestações","Gestações de alto risco"],"bar")}{series("Proporção de alto risco",["Alto risco (%)"],"bar",100)}</>;
  if (id === "idade") return <>{series("Cuidados por faixa etária",praticas,"bar",100)}{series("Gestações de alto risco",["Alto risco (%)"],"bar",100)}{series("Desempenho Gestacional parcial",["Pontuação média"],"bar",46)}</>;
  const pares = [["Consultas por gestação","B (%)"],["Exames e testes por gestação","G (%)"],["Saúde bucal por gestação","K (%)"]];
  return <>{series("Cumprimento das boas práticas por região",praticas,"bar",100)}
    {series("Procedimentos por gestação",pares.map(p=>p[0]),"bar")}
    {pares.map(([x,y])=><Painel key={x} titulo={x+" e cumprimento da prática "+y} opcoes={{
      tooltip:{trigger:"item",renderMode:"richText",formatter:(p:{name:string;value:number[]}) => p.name+" · "+p.value[0]+" por gestação · "+p.value[1]+"%"},
      grid:{left:60,right:25,bottom:55}, xAxis:{type:"value",name:x,nameLocation:"middle",nameGap:30},
      yAxis:{type:"value",min:0,max:100,name:y},series:[{type:"scatter",symbolSize:13,data:rows.map(r=>({name:r.Região,value:[r[x],r[y]]}))}]
    }}/>)}</>;
}
