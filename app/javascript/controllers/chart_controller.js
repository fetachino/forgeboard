import { Controller } from "@hotwired/stimulus"
import "chart.js"

// Chart.js is vendored as a UMD build; importing it installs window.Chart.
export default class extends Controller {
  static targets = ["canvas"]
  static values = {
    type: { type: String, default: "bar" },
    labels: Array,
    scores: Array,
    colors: Array,
    label: { type: String, default: "Score" }
  }

  connect() {
    const Chart = window.Chart
    if (!Chart) {
      console.warn("Chart.js did not load")
      return
    }

    const isRadar = this.typeValue === "radar"
    const colors = this.colorsValue.length > 0 ? this.colorsValue : this.scoresValue.map((score) => this.colorFor(score))

    this.chart = new Chart(this.canvasTarget.getContext("2d"), {
      type: isRadar ? "radar" : "bar",
      data: {
        labels: this.labelsValue,
        datasets: [{
          label: this.labelValue,
          data: this.scoresValue,
          backgroundColor: isRadar ? "rgba(61, 220, 151, 0.16)" : colors.map((color) => this.withAlpha(color, 0.75)),
          borderColor: isRadar ? "#3ddc97" : colors,
          borderWidth: isRadar ? 2 : 1,
          pointBackgroundColor: "#3ddc97",
          pointBorderColor: "#07110c",
          pointRadius: isRadar ? 3 : 0,
          pointHoverRadius: 4,
          borderRadius: isRadar ? 0 : 4,
          maxBarThickness: 38
        }]
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        indexAxis: isRadar ? undefined : "y",
        animation: { duration: 450 },
        layout: { padding: isRadar ? 10 : 0 },
        plugins: {
          legend: { display: false },
          tooltip: {
            backgroundColor: "#141d29",
            borderColor: "#2c3c4f",
            borderWidth: 1,
            titleColor: "#e8eef5",
            bodyColor: "#97a6b8",
            padding: 10,
            displayColors: false,
            callbacks: { label: (context) => `${context.parsed.r ?? context.parsed.x ?? context.parsed.y} / 100` }
          }
        },
        scales: isRadar
          ? {
              r: {
                min: 0,
                max: 100,
                beginAtZero: true,
                ticks: { stepSize: 25, color: "#6d7d8f", backdropColor: "transparent", font: { size: 10 } },
                grid: { color: "rgba(255, 255, 255, 0.08)" },
                angleLines: { color: "rgba(255, 255, 255, 0.08)" },
                pointLabels: { color: "#c8d6e6", font: { size: 10 } }
              }
            }
          : {
              x: { min: 0, max: 100, grid: { color: "rgba(255, 255, 255, 0.07)" }, ticks: { color: "#6d7d8f", font: { size: 10 } } },
              y: { grid: { display: false }, ticks: { color: "#c8d6e6", font: { size: 11 } } }
            }
      }
    })
  }

  disconnect() {
    this.chart?.destroy()
    this.chart = null
  }

  colorFor(score) {
    if (score === null || score === undefined) return "#5f7184"
    if (score >= 85) return "#3ddc97"
    if (score >= 70) return "#66aaff"
    if (score >= 55) return "#f0b95b"
    return "#ff7b7b"
  }

  withAlpha(hex, alpha) {
    const value = hex.replace("#", "")
    const bigint = parseInt(value, 16)
    const r = (bigint >> 16) & 255
    const g = (bigint >> 8) & 255
    const b = bigint & 255
    return `rgba(${r}, ${g}, ${b}, ${alpha})`
  }
}
