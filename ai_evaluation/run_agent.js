/**
 * Runs the AI Agent on every message in a labelled CSV and saves predictions.
 *
 * PowerShell (from the ai_evaluation folder):
 *   $env:GEMINI_API_KEY="your-key"
 *   node run_agent.js sample_messages.csv predictions.csv
 */
const fs = require("fs");
const path = require("path");
const { analyseMessage } = require(path.join(__dirname, "..", "functions", "agent.js"));

function parseCsv(text) {
  const rows = [];
  let row = [], cell = "", q = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (q) {
      if (c === '"' && text[i + 1] === '"') { cell += '"'; i++; }
      else if (c === '"') q = false;
      else cell += c;
    } else if (c === '"') q = true;
    else if (c === ",") { row.push(cell); cell = ""; }
    else if (c === "\n" || c === "\r") {
      if (c === "\r" && text[i + 1] === "\n") i++;
      row.push(cell); cell = "";
      if (row.some((x) => x !== "")) rows.push(row);
      row = [];
    } else cell += c;
  }
  if (cell || row.length) { row.push(cell); rows.push(row); }
  const [head, ...body] = rows;
  return body.map((r) => Object.fromEntries(head.map((h, i) => [h, r[i]])));
}
const esc = (s) => `"${String(s).replace(/"/g, '""')}"`;

async function main() {
  const [input = "sample_messages.csv", output = "predictions.csv"] = process.argv.slice(2);
  const rows = parseCsv(fs.readFileSync(input, "utf8"));
  const out = ["id,language,label,predicted,categories,latency_ms,reason"];
  for (const r of rows) {
    const t0 = Date.now();
    let res;
    try {
      res = await analyseMessage({ apiKey: process.env.GEMINI_API_KEY, model: process.env.GEMINI_MODEL, text: r.text });
    } catch (e) {
      res = { risk_level: "unassessed", categories: [], reason: String(e.message || e) };
    }
    const ms = Date.now() - t0;
    console.log(`${r.id}\t${r.label}\t-> ${res.risk_level}\t${ms}ms`);
    out.push([r.id, r.language, r.label, res.risk_level, esc(res.categories.join(";")), ms, esc(res.reason)].join(","));
  }
  fs.writeFileSync(output, "﻿" + out.join("\n"), "utf8");
  console.log(`Saved ${output}. Now run:  python evaluate.py ${output}`);
}
main();
