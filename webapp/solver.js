// Pipe Frame Analyzer - web version of the PipeFrameAdvanced.m solver.
// Units everywhere: kN, m, rad, t (= kN s^2/m), stress kN/m^2.
// Port of: pf_section, pf_element, pf_build_model, pf_solve, pf_fef, pf_internal,
// pf_mass, pf_modal, pf_timefun, pf_newmark, pf_dynamic, pf_compare, pf_sweep, pf_template.
"use strict";
const PF = (() => {

const PIPES = [
  ["NPS 1-1/2 Sch 40", 48.3, 3.68], ["NPS 1-1/2 Sch 80", 48.3, 5.08],
  ["NPS 2 Sch 40", 60.3, 3.91], ["NPS 2 Sch 80", 60.3, 5.54],
  ["NPS 2-1/2 Sch 40", 73.0, 5.16], ["NPS 2-1/2 Sch 80", 73.0, 7.01],
  ["NPS 3 Sch 40", 88.9, 5.49], ["NPS 3 Sch 80", 88.9, 7.62],
  ["NPS 4 Sch 40", 114.3, 6.02], ["NPS 4 Sch 80", 114.3, 8.56],
  ["NPS 5 Sch 40", 141.3, 6.55], ["NPS 5 Sch 80", 141.3, 9.53],
  ["NPS 6 Sch 40", 168.3, 7.11], ["NPS 6 Sch 80", 168.3, 10.97],
  ["NPS 8 Sch 40", 219.1, 8.18], ["NPS 8 Sch 80", 219.1, 12.70],
  ["NPS 10 Sch 40", 273.0, 9.27], ["NPS 10 Sch 80", 273.0, 15.09],
  ["NPS 12 Sch 40", 323.8, 10.31], ["NPS 12 Sch 80", 323.8, 17.48]];
const MATS = [
  ["ASTM A36", 200, 250, 7850, "ASTM A36 min. yield 250 MPa"],
  ["ASTM A53 / A106 Gr.B", 200, 241, 7850, "Pipe grade, min. yield 35 ksi = 241 MPa"],
  ["API 5L Gr.B", 200, 245, 7850, "Line pipe, min. yield 245 MPa"],
  ["API 5L X42", 200, 290, 7850, "Line pipe, min. yield 290 MPa"],
  ["API 5L X52", 200, 359, 7850, "Line pipe, min. yield 359 MPa"],
  ["EN S235", 210, 235, 7850, "EN 10025, E = 210 GPa (EC3)"],
  ["EN S275", 210, 275, 7850, "EN 10025, E = 210 GPa (EC3)"],
  ["EN S355", 210, 355, 7850, "EN 10025, E = 210 GPa (EC3)"],
  ["Stainless 304", 193, 205, 8000, "ASTM A312 TP304, 0.2% proof 205 MPa"]];
const CONTENTS = [["Empty", 0], ["Natural gas (7 MPa)", 60], ["Crude oil", 850], ["Water", 1000]];
const SUPPORTS = { "Fixed": [1, 1, 1], "Pin": [1, 1, 0], "Roller (v restrained)": [0, 1, 0],
                   "Roller (u restrained)": [1, 0, 0], "Free": [0, 0, 0] };
const LOAD_DIRS = ["Global Y", "Global X", "Local (perpendicular)", "Local (axial)"];
const TIME_FUNS = ["Half-sine pulse (vehicle impact)", "Rectangular pulse", "Triangular pulse (blast)",
  "Step (suddenly applied)", "Ramp to constant", "Harmonic sin(2 pi f t)"];
const SWEEPS = ["Main pipe wall thickness", "Main pipe outer diameter", "Brace outer diameter",
  "Support spring stiffness", "Elastic modulus E", "Load factor"];
const TEMPLATES = ["Multi-bay pipe rack", "Portal frame", "Pipe bridge truss (Pratt)",
  "T-support (cantilever pipe support)", "Copy of braced pipe frame (sketch)"];

// ---------------------------------------------------------------- linear algebra
const zeros = (n, m) => Array.from({ length: n }, () => new Float64Array(m));
function clone(o) { return JSON.parse(JSON.stringify(o)); }

function luFactor(A) {
  const n = A.length, a = A.map(r => Float64Array.from(r)), piv = new Int32Array(n);
  let maxA = 0;
  for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) maxA = Math.max(maxA, Math.abs(a[i][j]));
  let minP = Infinity;
  for (let k = 0; k < n; k++) {
    let p = k, mx = Math.abs(a[k][k]);
    for (let i = k + 1; i < n; i++) if (Math.abs(a[i][k]) > mx) { mx = Math.abs(a[i][k]); p = i; }
    piv[k] = p;
    if (p !== k) { const t = a[k]; a[k] = a[p]; a[p] = t; }
    const akk = a[k][k];
    minP = Math.min(minP, Math.abs(akk));
    if (akk === 0) continue;
    const ak = a[k];
    for (let i = k + 1; i < n; i++) {
      const ai = a[i], f = ai[k] / akk;
      ai[k] = f;
      if (f !== 0) for (let j = k + 1; j < n; j++) ai[j] -= f * ak[j];
    }
  }
  return { a, piv, n, ratio: n ? minP / (maxA || 1) : 0 };
}
function luSolve(F, b) {
  const { a, piv, n } = F, x = Float64Array.from(b);
  for (let k = 0; k < n; k++) { const p = piv[k]; if (p !== k) { const t = x[k]; x[k] = x[p]; x[p] = t; } }
  for (let i = 0; i < n; i++) { let s = x[i]; const ai = a[i]; for (let j = 0; j < i; j++) s -= ai[j] * x[j]; x[i] = s; }
  for (let i = n - 1; i >= 0; i--) { let s = x[i]; const ai = a[i]; for (let j = i + 1; j < n; j++) s -= ai[j] * x[j]; x[i] = s / ai[i]; }
  return x;
}
function matVec(A, x) { const n = A.length, y = new Float64Array(n); for (let i = 0; i < n; i++) { let s = 0; const r = A[i]; for (let j = 0; j < x.length; j++) s += r[j] * x[j]; y[i] = s; } return y; }
function sub(A, idx) { return idx.map(i => Float64Array.from(idx, j => A[i][j])); }
function cholesky(A) {
  const n = A.length, L = zeros(n, n);
  for (let j = 0; j < n; j++) {
    let s = A[j][j];
    for (let k = 0; k < j; k++) s -= L[j][k] * L[j][k];
    if (!(s > 0)) throw new Error("Mass matrix is not positive definite (a free joint has no mass).");
    const d = Math.sqrt(s); L[j][j] = d;
    for (let i = j + 1; i < n; i++) { let t = A[i][j]; for (let k = 0; k < j; k++) t -= L[i][k] * L[j][k]; L[i][j] = t / d; }
  }
  return L;
}
function jacobiEig(S) {
  const n = S.length, a = S.map(r => Float64Array.from(r)), V = zeros(n, n);
  for (let i = 0; i < n; i++) V[i][i] = 1;
  let scale = 0; for (let i = 0; i < n; i++) scale += a[i][i] * a[i][i];
  for (let sweep = 0; sweep < 100; sweep++) {
    let off = 0;
    for (let p = 0; p < n; p++) for (let q = p + 1; q < n; q++) off += a[p][q] * a[p][q];
    if (off <= 1e-26 * scale) break;
    for (let p = 0; p < n; p++) for (let q = p + 1; q < n; q++) {
      const apq = a[p][q];
      if (Math.abs(apq) < 1e-300) continue;
      const th = (a[q][q] - a[p][p]) / (2 * apq);
      const t = (th >= 0 ? 1 : -1) / (Math.abs(th) + Math.sqrt(th * th + 1));
      const c = 1 / Math.sqrt(t * t + 1), s = t * c;
      for (let k = 0; k < n; k++) { const akp = a[k][p], akq = a[k][q]; a[k][p] = c * akp - s * akq; a[k][q] = s * akp + c * akq; }
      for (let k = 0; k < n; k++) { const apk = a[p][k], aqk = a[q][k]; a[p][k] = c * apk - s * aqk; a[q][k] = s * apk + c * aqk; }
      for (let k = 0; k < n; k++) { const vkp = V[k][p], vkq = V[k][q]; V[k][p] = c * vkp - s * vkq; V[k][q] = s * vkp + c * vkq; }
    }
  }
  return { vals: Array.from({ length: n }, (_, i) => a[i][i]), V };
}
// generalized symmetric eigenproblem K v = lambda M v, eigenvectors M-normalised, sorted ascending
function geneig(K, M) {
  const n = K.length, L = cholesky(M);
  const fwd = b => { const x = Float64Array.from(b); for (let i = 0; i < n; i++) { let s = x[i]; for (let k = 0; k < i; k++) s -= L[i][k] * x[k]; x[i] = s / L[i][i]; } return x; };
  const bwd = b => { const x = Float64Array.from(b); for (let i = n - 1; i >= 0; i--) { let s = x[i]; for (let k = i + 1; k < n; k++) s -= L[k][i] * x[k]; x[i] = s / L[i][i]; } return x; };
  const X = zeros(n, n);                           // X = L^-1 K  (column by column)
  for (let j = 0; j < n; j++) { const col = fwd(Float64Array.from(K, r => r[j])); for (let i = 0; i < n; i++) X[i][j] = col[i]; }
  const C = zeros(n, n);                           // C = L^-1 X^T
  for (let j = 0; j < n; j++) { const col = fwd(X[j]); for (let i = 0; i < n; i++) C[i][j] = col[i]; }
  for (let i = 0; i < n; i++) for (let j = i + 1; j < n; j++) { const m = (C[i][j] + C[j][i]) / 2; C[i][j] = m; C[j][i] = m; }
  const { vals, V } = jacobiEig(C);
  const order = vals.map((v, i) => i).sort((p, q) => vals[p] - vals[q]);
  const vecs = order.map(k => {
    const v = bwd(Float64Array.from(V, r => r[k]));
    const Mv = matVec(M, v); let nrm = 0; for (let i = 0; i < n; i++) nrm += v[i] * Mv[i];
    nrm = Math.sqrt(nrm); let im = 0;
    for (let i = 0; i < n; i++) if (Math.abs(v[i]) > Math.abs(v[im])) im = i;
    const sg = v[im] < 0 ? -1 : 1;
    for (let i = 0; i < n; i++) v[i] *= sg / nrm;
    return v;
  });
  return { vals: order.map(k => vals[k]), vecs };
}

// ---------------------------------------------------------------- input data
function defaults() {
  return {
    H: 4, a: 4, b: 6, c: 4,
    material: "ASTM A36", E: 200e6, fy: 250e3, rho: 7850,
    mainPipe: "NPS 6 Sch 40", mainDo: 0.1683, mainT: 0.00711,
    bracePipe: "NPS 3 Sch 40", braceDo: 0.0889, braceT: 0.00549,
    Kbuck: 1.0,
    braces: [true, true, true, true], braceType: "Pinned", braceAlpha: 1.0,
    endDiagFrame: true, memberBE: true,
    supTypes: ["Fixed", "Fixed", "Free", "Free", "Fixed", "Fixed"],
    supportMode: "Rigid", ks: 5e4, kth: 1e4,
    loadTable: [[3, 100, 0, 0]],
    driftLimit: 200,
    structure: "Braced pipe frame (sketch)",
    memLoadTable: [["CD", "Global Y", 0]],
    selfWeight: false, content: "Empty", jointMass: 0,
    W3: 4.0, Fz3: 50, FzNode3: 3, nu: 0.3,
    ties3: true, planBrace3: false, sideBrace3: false, loadBoth3: false,
    templateName: "Multi-bay pipe rack",
    templatePar: { nb: 3, nt: 2, B: 6, Ht: 4, brace: "X-brace end bays", wp: -8, Fl: 20 },
    custom: template("Multi-bay pipe rack", { nb: 3, nt: 2, B: 6, Ht: 4, brace: "X-brace end bays", wp: -8, Fl: 20 })
  };
}

function template(name, g) {
  const cs = { nodes: [], members: [], jloads: [], mloads: [] };
  let nb = Math.max(1, Math.round(g.nb)), nt = Math.max(1, Math.round(g.nt));
  const B = g.B, Ht = g.Ht;
  if (name === "Multi-bay pipe rack" || name === "Portal frame") {
    if (name === "Portal frame") { nb = 1; nt = 1; }
    const nm = (c, r) => `N${c}${r}`;
    for (let r = 0; r <= nt; r++) for (let c = 0; c <= nb; c++) cs.nodes.push([nm(c, r), c * B, r * Ht, r === 0 ? "Fixed" : "Free"]);
    for (let r = 1; r <= nt; r++) {
      for (let c = 0; c <= nb; c++) cs.members.push([`C${c}${r}`, nm(c, r - 1), nm(c, r), "Main pipe", "Rigid"]);
      for (let c = 1; c <= nb; c++) {
        const bn = `B${c}${r}`;
        cs.members.push([bn, nm(c - 1, r), nm(c, r), "Main pipe", "Rigid"]);
        if (g.wp !== 0) cs.mloads.push([bn, "Global Y", g.wp]);
      }
      if (g.Fl !== 0) cs.jloads.push([nm(0, r), g.Fl, 0, 0]);
      for (let c = 1; c <= nb; c++) {
        let use = false, x = false;
        if (g.brace === "X-brace end bays") { use = c === 1 || c === nb; x = true; }
        else if (g.brace === "X-brace all bays") { use = true; x = true; }
        else if (g.brace === "Diagonal every bay") { use = true; x = false; }
        if (use) {
          cs.members.push([`D${c}${r}a`, nm(c - 1, r - 1), nm(c, r), "Brace pipe", "Pinned"]);
          if (x) cs.members.push([`D${c}${r}b`, nm(c, r - 1), nm(c - 1, r), "Brace pipe", "Pinned"]);
        }
      }
    }
  } else if (name === "Pipe bridge truss (Pratt)") {
    for (let c = 0; c <= nb; c++) cs.nodes.push([`L${c}`, c * B, 0, c === 0 ? "Pin" : c === nb ? "Roller (v restrained)" : "Free"]);
    for (let c = 0; c <= nb; c++) cs.nodes.push([`U${c}`, c * B, Ht, "Free"]);
    for (let c = 1; c <= nb; c++) {
      cs.members.push([`BC${c}`, `L${c - 1}`, `L${c}`, "Main pipe", "Rigid"]);
      cs.members.push([`TC${c}`, `U${c - 1}`, `U${c}`, "Main pipe", "Rigid"]);
      if (g.wp !== 0) cs.mloads.push([`BC${c}`, "Global Y", g.wp]);
      if (c <= nb / 2) cs.members.push([`DG${c}`, `U${c - 1}`, `L${c}`, "Brace pipe", "Pinned"]);
      else cs.members.push([`DG${c}`, `L${c - 1}`, `U${c}`, "Brace pipe", "Pinned"]);
    }
    for (let c = 0; c <= nb; c++) cs.members.push([`V${c}`, `L${c}`, `U${c}`, "Main pipe", "Rigid"]);
    if (g.Fl !== 0) cs.jloads.push(["U0", g.Fl, 0, 0]);
  } else if (name === "T-support (cantilever pipe support)") {
    const a = B / 2;
    cs.nodes = [["Base", 0, 0, "Fixed"], ["Top", 0, Ht, "Free"], ["Left", -a, Ht, "Free"], ["Right", a, Ht, "Free"]];
    cs.members = [["Post", "Base", "Top", "Main pipe", "Rigid"], ["ArmL", "Left", "Top", "Main pipe", "Rigid"], ["ArmR", "Top", "Right", "Main pipe", "Rigid"]];
    cs.jloads = [["Left", 0, -Math.abs(g.wp) * B / 2, 0], ["Right", 0, -Math.abs(g.wp) * B / 2, 0], ["Top", g.Fl, 0, 0]];
  } else if (name === "Copy of braced pipe frame (sketch)") {
    const p = defaults(), m = buildModel(p);
    m.nodes.forEach((xy, n) => cs.nodes.push([m.names[n], xy[0], xy[1], m.support[n].every(v => v) ? "Fixed" : "Free"]));
    m.elems.forEach((ij, e) => cs.members.push([m.enames[e], m.names[ij[0]], m.names[ij[1]], m.etype[e] === 1 ? "Main pipe" : "Brace pipe", m.truss[e] ? "Pinned" : "Rigid"]));
    cs.jloads = [["C", 100, 0, 0]];
  } else throw new Error(`Unknown template "${name}".`);
  if (!cs.jloads.length) cs.jloads = [[cs.nodes[cs.nodes.length - 1][0], 0, 0, 0]];
  if (!cs.mloads.length) cs.mloads = [[cs.members[0][0], "Global Y", 0]];
  return cs;
}

function section(Do, t) {
  if (!(t > 0 && t < Do / 2)) throw new Error("Wall thickness must satisfy 0 < t < Do/2.");
  const Di = Do - 2 * t, A = Math.PI / 4 * (Do * Do - Di * Di), I = Math.PI / 64 * (Do ** 4 - Di ** 4);
  return { Do, t, Di, A, I, S: I / (Do / 2), r: Math.sqrt(I / A) };
}

function elementK(E, A, I, L, isTruss) {
  const a = E * A / L;
  let b1 = 0, b2 = 0, b3 = 0, b4 = 0;
  if (!isTruss) { b1 = 12 * E * I / L ** 3; b2 = 6 * E * I / L ** 2; b3 = 4 * E * I / L; b4 = 2 * E * I / L; }
  return [[a, 0, 0, -a, 0, 0], [0, b1, b2, 0, -b1, b2], [0, b2, b3, 0, -b2, b4],
          [-a, 0, 0, a, 0, 0], [0, -b1, -b2, 0, b1, -b2], [0, b2, b4, 0, -b2, b3]];
}
function Tmat(c, s) { return [[c, s, 0, 0, 0, 0], [-s, c, 0, 0, 0, 0], [0, 0, 1, 0, 0, 0], [0, 0, 0, c, s, 0], [0, 0, 0, -s, c, 0], [0, 0, 0, 0, 0, 1]]; }
function mul(A, B) { const n = A.length, m = B[0].length, r = B.length; return Array.from({ length: n }, (_, i) => Array.from({ length: m }, (_, j) => { let s = 0; for (let k = 0; k < r; k++) s += A[i][k] * B[k][j]; return s; })); }
function tr(A) { return A[0].map((_, j) => A.map(r => r[j])); }
function mv(A, x) { return A.map(r => r.reduce((s, v, j) => s + v * x[j], 0)); }

function supportCode(type) {
  const r = SUPPORTS[type];
  if (!r) throw new Error(`Unknown support type "${type}".`);
  return r.slice();
}

function sketchTopology(p) {
  const { H, a, b, c } = p;
  const nodes = [[0, 0], [a, 0], [a, H], [a + b, H], [a + b, 0], [a + b + c, 0]];
  const names = ["A", "B", "C", "D", "E", "F"];
  const elems = [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5]];
  const enames = ["AB", "BC", "CD", "DE", "EF"];
  const etype = [1, 1, 1, 1, 1];
  let bdTop = 3;
  const alpha = Math.min(Math.max(p.braceAlpha, 0.05), 1);
  if (p.braces[1] && alpha < 1 - 1e-9) {
    nodes.push([nodes[2][0] + alpha * (nodes[3][0] - nodes[2][0]), nodes[2][1] + alpha * (nodes[3][1] - nodes[2][1])]);
    names.push("G");
    const g = nodes.length - 1;
    elems[2] = [2, g]; enames[2] = "CG";
    elems.push([g, 3]); enames.push("GD"); etype.push(1);
    bdTop = g;
  }
  if (p.memberBE) { elems.push([1, 4]); enames.push("BE"); etype.push(1); }
  const braceDef = [[[0, 2], "AC"], [[1, bdTop], "B" + names[bdTop]], [[2, 4], "CE"], [[3, 5], "DF"]];
  for (let k = 0; k < 4; k++) if (p.braces[k]) {
    elems.push(braceDef[k][0].slice()); enames.push(braceDef[k][1]);
    etype.push(p.endDiagFrame && (k === 0 || k === 3) ? 1 : 2);
  }
  const truss = etype.map(t => t === 2 && p.braceType.toLowerCase() === "pinned");
  const nN = nodes.length;
  const support = Array.from({ length: nN }, () => [0, 0, 0]);
  for (let n = 0; n < 6; n++) support[n] = supportCode(p.supTypes[n]);
  const loads = Array.from({ length: nN }, () => [0, 0, 0]);
  for (const row of p.loadTable) {
    const n = Math.round(row[0]) - 1;
    if (n >= 0 && n < 6) for (let k = 0; k < 3; k++) loads[n][k] += +row[k + 1] || 0;
  }
  return { nodes, names, elems, enames, etype, truss, support, loads };
}

function customTopology(cs) {
  const N = cs.nodes, M = cs.members;
  if (N.length < 2 || M.length < 1) throw new Error("Structure editor: define at least 2 nodes and 1 member.");
  const names = N.map(r => String(r[0]).trim());
  if (new Set(names).size < names.length) throw new Error("Structure editor: node names must be unique.");
  const nodes = N.map(r => [+r[1], +r[2]]);
  if (nodes.some(xy => !isFinite(xy[0]) || !isFinite(xy[1]))) throw new Error("Structure editor: node coordinates must be numbers.");
  const support = N.map(r => supportCode(r[3]));
  const enames = M.map(r => String(r[0]).trim());
  if (new Set(enames).size < enames.length) throw new Error("Structure editor: member names must be unique.");
  const elems = [], etype = [], truss = [];
  for (const r of M) {
    const i = names.indexOf(String(r[1]).trim()), j = names.indexOf(String(r[2]).trim());
    if (i < 0 || j < 0) throw new Error(`Member ${r[0]}: unknown node "${r[1]}" or "${r[2]}".`);
    if (i === j) throw new Error(`Member ${r[0]}: both ends are the same node.`);
    if (Math.hypot(nodes[j][0] - nodes[i][0], nodes[j][1] - nodes[i][1]) < 1e-9) throw new Error(`Member ${r[0]} has zero length.`);
    elems.push([i, j]);
    etype.push(String(r[3]).toLowerCase().startsWith("brace") ? 2 : 1);
    truss.push(String(r[4]).toLowerCase() === "pinned");
  }
  const loads = nodes.map(() => [0, 0, 0]);
  cs.jloads.forEach((r, k) => {
    const v = [+r[1] || 0, +r[2] || 0, +r[3] || 0];
    if (v.every(x => x === 0)) return;
    const n = names.indexOf(String(r[0]).trim());
    if (n < 0) throw new Error(`Joint load row ${k + 1}: unknown node "${r[0]}".`);
    for (let q = 0; q < 3; q++) loads[n][q] += v[q];
  });
  return { nodes, names, elems, enames, etype, truss, support, loads };
}

function isCustomP(p) { return String(p.structure || "").toLowerCase().startsWith("custom"); }

function buildModel(p) {
  const isCustom = isCustomP(p);
  const t = isCustom ? customTopology(p.custom) : sketchTopology(p);
  const { nodes, names, elems, enames, etype, truss, support, loads } = t;
  const nN = nodes.length, nE = elems.length;
  const mainSec = section(p.mainDo, p.mainT), braceSec = section(p.braceDo, p.braceT);
  const A = [], I = [], S = [], Di = [];
  for (let e = 0; e < nE; e++) { const s = etype[e] === 1 ? mainSec : braceSec; A.push(s.A); I.push(s.I); S.push(s.S); Di.push(s.Di); }
  const dirOf = e => { const i = elems[e][0], j = elems[e][1], dx = nodes[j][0] - nodes[i][0], dy = nodes[j][1] - nodes[i][1], L = Math.hypot(dx, dy); return [dx / L, dy / L]; };
  const wglob = Array.from({ length: nE }, () => [0, 0]);
  const ML = isCustom ? p.custom.mloads : p.memLoadTable;
  ML.forEach((r, k) => {
    const w = +r[2];
    if (!isFinite(w)) throw new Error(`Member load row ${k + 1}: w must be a number.`);
    if (w === 0) return;
    const e = enames.findIndex(n => n.toLowerCase() === String(r[0]).trim().toLowerCase());
    if (e < 0) throw new Error(`Member load row ${k + 1}: unknown member "${r[0]}". Members are: ${enames.join(", ")}`);
    const [c, s] = dirOf(e);
    let g;
    switch (r[1]) {
      case "Global Y": g = [0, w]; break;
      case "Global X": g = [w, 0]; break;
      case "Local (perpendicular)": g = [-s * w, c * w]; break;
      case "Local (axial)": g = [c * w, s * w]; break;
      default: throw new Error(`Member load row ${k + 1}: unknown direction "${r[1]}".`);
    }
    wglob[e][0] += g[0]; wglob[e][1] += g[1];
  });
  const cRow = CONTENTS.find(r => r[0] === p.content), rhoC = cRow ? cRow[1] : 0;
  const mbar = A.map((a, e) => p.rho * a + (etype[e] === 1 ? rhoC * Math.PI / 4 * Di[e] ** 2 : 0));
  const wself = mbar.map(m => -m * 9.81 / 1000);
  if (p.selfWeight) for (let e = 0; e < nE; e++) wglob[e][1] += wself[e];
  const wloc = wglob.map((g, e) => { const [c, s] = dirOf(e); return [c * g[0] + s * g[1], -s * g[0] + c * g[1]]; });
  const model = {
    nodes, names, elems, enames, etype, truss, support, loads, wglob, wloc, A, I, S, Di, wself,
    mbar: mbar.map(m => m / 1000), jointMass: support.map(s => s.some(v => v) ? 0 : (p.jointMass || 0)),
    content: p.content, selfWeight: !!p.selfWeight,
    ks: p.supportMode === "Rigid" ? Infinity : p.ks, kth: p.supportMode === "Rigid" ? Infinity : p.kth,
    E: p.E, fy: p.fy, rho: p.rho, Kbuck: p.Kbuck, mainSec, braceSec, braceType: p.braceType,
    isCustom, driftLimit: p.driftLimit
  };
  if (isCustom) {
    const Y = nodes.map(n => n[1]);
    let freeN = nodes.map((_, n) => n).filter(n => !support[n].some(v => v));
    if (!freeN.length) freeN = nodes.map((_, n) => n);
    let best = freeN[0];
    for (const n of freeN) if (Y[n] - 1e-6 * nodes[n][0] > Y[best] - 1e-6 * nodes[best][0]) best = n;
    model.topNode = best;
    model.H = Math.max(...Y) - Math.min(...Y);
    if (model.H <= 0) { const X = nodes.map(n => n[0]); model.H = Math.max(...X) - Math.min(...X); }
  } else { model.H = p.H; model.topNode = 2; }
  return model;
}

function fef(wx, wy, L, isTruss) {
  return isTruss ? [-wx * L / 2, -wy * L / 2, 0, -wx * L / 2, -wy * L / 2, 0]
                 : [-wx * L / 2, -wy * L / 2, -wy * L * L / 12, -wx * L / 2, -wy * L / 2, wy * L * L / 12];
}

function solve(model) {
  const nN = model.nodes.length, nE = model.elems.length, ndof = 3 * nN;
  const K = zeros(ndof, ndof), Feq = new Float64Array(ndof), el = [];
  for (let e = 0; e < nE; e++) {
    const [i, j] = model.elems[e];
    const dx = model.nodes[j][0] - model.nodes[i][0], dy = model.nodes[j][1] - model.nodes[i][1];
    const L = Math.hypot(dx, dy), c = dx / L, s = dy / L;
    const k = elementK(model.E, model.A[e], model.I[e], L, model.truss[e]), T = Tmat(c, s);
    const kg = mul(tr(T), mul(k, T));
    const dof = [3 * i, 3 * i + 1, 3 * i + 2, 3 * j, 3 * j + 1, 3 * j + 2];
    for (let a = 0; a < 6; a++) for (let b = 0; b < 6; b++) K[dof[a]][dof[b]] += kg[a][b];
    const FEF = fef(model.wloc[e][0], model.wloc[e][1], L, model.truss[e]);
    const g = mv(tr(T), FEF);
    for (let a = 0; a < 6; a++) Feq[dof[a]] -= g[a];
    el.push({ i, j, L, c, s, k, T, kg, dof, FEF });
  }
  const Fj = new Float64Array(ndof);
  model.loads.forEach((l, n) => { Fj[3 * n] = l[0]; Fj[3 * n + 1] = l[1]; Fj[3 * n + 2] = l[2]; });
  const F = Fj.map((v, d) => v + Feq[d]);
  const supDof = [];
  model.support.forEach((s, n) => s.forEach((v, k) => { if (v) supDof.push(3 * n + k); }));
  const Kt = K.map(r => Float64Array.from(r));
  const Ksp = new Float64Array(ndof);
  let fixed = new Set();
  if (!isFinite(model.ks)) supDof.forEach(d => fixed.add(d));
  else supDof.forEach(d => { Ksp[d] = d % 3 === 2 ? model.kth : model.ks; Kt[d][d] += Ksp[d]; });
  let maxK = 0;
  for (const r of Kt) for (const v of r) maxK = Math.max(maxK, Math.abs(v));
  for (let d = 2; d < ndof; d += 3) if (Kt[d].every(v => Math.abs(v) < 1e-12 * maxK)) fixed.add(d);
  const free = [];
  for (let d = 0; d < ndof; d++) if (!fixed.has(d)) free.push(d);
  if (!free.length) throw new Error("Every degree of freedom is restrained: nothing to solve.");
  const Kff = sub(Kt, free);
  const LU = luFactor(Kff);
  if (LU.ratio < 1e-12) throw new Error("Stiffness matrix is singular: the structure is unstable (mechanism). Check supports and member connections.");
  const Uf = luSolve(LU, free.map(d => F[d]));
  const U = new Float64Array(ndof);
  free.forEach((d, k) => U[d] = Uf[k]);
  const KU = matVec(K, U);
  const R = new Float64Array(ndof);
  supDof.forEach(d => R[d] = KU[d] - F[d]);
  const out = { N: [], V: [], Mi: [], Mj: [], Mmax: [], sig: [], util: [], Pcr: [], buck: [], mass: [], q: [] };
  for (let e = 0; e < nE; e++) {
    const E = el[e], d = E.dof.map(x => U[x]);
    const qe = mv(E.k, mv(E.T, d)).map((v, a) => v + E.FEF[a]);
    out.q.push(qe);
    out.N.push((qe[3] - qe[0]) / 2); out.V.push(qe[1]); out.Mi.push(qe[2]); out.Mj.push(qe[5]);
    let Mm = 0;
    for (let k = 0; k <= 40; k++) { const x = E.L * k / 40; Mm = Math.max(Mm, Math.abs(-qe[2] + qe[1] * x + model.wloc[e][1] * x * x / 2)); }
    out.Mmax.push(Mm);
    const Nmax = Math.max(Math.abs(qe[0]), Math.abs(qe[3]));
    const sg = Nmax / model.A[e] + Mm / model.S[e];
    out.sig.push(sg); out.util.push(sg / model.fy);
    const Pcr = Math.PI ** 2 * model.E * model.I[e] / (model.Kbuck * E.L) ** 2;
    out.Pcr.push(Pcr); out.buck.push(Math.max(-out.N[e], 0) / Pcr);
    out.mass.push(model.rho * model.A[e] * E.L);
  }
  const eq = [0, 0, 0];
  for (let n = 0; n < nN; n++) {
    const fx = F[3 * n] + R[3 * n], fy = F[3 * n + 1] + R[3 * n + 1], m = F[3 * n + 2] + R[3 * n + 2];
    eq[0] += fx; eq[1] += fy; eq[2] += model.nodes[n][0] * fy - model.nodes[n][1] * fx + m;
  }
  const uTop = U[3 * model.topNode];
  const Px = model.loads.reduce((s, l) => s + l[0], 0);
  const Klat = Math.abs(Px) > 0 && Math.abs(uTop) > 0 ? Px / uTop : NaN;
  const iu = argmax(out.util), ib = argmax(out.buck);
  const totalMass = out.mass.reduce((a, b) => a + b, 0);
  const braceMass = out.mass.reduce((a, m, e) => a + (model.etype[e] === 2 ? m : 0), 0);
  return Object.assign(out, {
    K, Kt, Ksp, Kff, LU, F, Fj, Feq, U, R, free, fixed: [...fixed].sort((a, b) => a - b), supDof, el, eq, uTop, Klat,
    totalMass, braceMass, driftAllow: model.H / model.driftLimit, driftOK: Math.abs(uTop) <= model.H / model.driftLimit,
    maxUtil: out.util[iu], maxUtilMember: model.enames[iu], maxBuck: out.buck[ib], maxBuckMember: model.enames[ib], wfac: 1
  });
}
function argmax(a) { let k = 0; for (let i = 1; i < a.length; i++) if (a[i] > a[k]) k = i; return k; }

// internal forces along member e at local x (m from end i); N tension +, M sagging +
function internal(model, q, e, x, fac = 1) {
  const w = model.wloc[e];
  return { N: -q[0] - fac * w[0] * x, V: q[1] + fac * w[1] * x, M: -q[2] + q[1] * x + fac * w[1] * x * x / 2 };
}

// deformed shape of member e: points [X, Y] for displacement vector U (global), scale sc
function memberShape(model, res, e, U, sc, fac = 1, nPts = 16) {
  const E = res.el[e], d = mv(E.T, E.dof.map(x => U[x]));
  const L = E.L, [xi, yi] = model.nodes[E.i], wy = fac * model.wloc[e][1], EI = model.E * model.I[e];
  const pts = [];
  for (let k = 0; k <= nPts; k++) {
    const t = k / nPts, x = t * L;
    const u = (1 - t) * d[0] + t * d[3];
    let v;
    if (model.truss[e]) v = (1 - t) * d[1] + t * d[4] + wy * x * (L ** 3 - 2 * L * x * x + x ** 3) / (24 * EI);
    else v = (1 - 3 * t * t + 2 * t ** 3) * d[1] + (t - 2 * t * t + t ** 3) * L * d[2] + (3 * t * t - 2 * t ** 3) * d[4] + (-t * t + t ** 3) * L * d[5] + wy * x * x * (L - x) ** 2 / (24 * EI);
    pts.push([xi + x * E.c + sc * (u * E.c - v * E.s), yi + x * E.s + sc * (u * E.s + v * E.c), Math.hypot(u, v)]);
  }
  return pts;
}
function maxDefl(model, res, U, fac = 1) {
  let m = 0;
  for (let e = 0; e < model.elems.length; e++) for (const p of memberShape(model, res, e, U, 1, fac, 10)) m = Math.max(m, p[2]);
  return m;
}

// ---------------------------------------------------------------- dynamics
function massLocal(m, L) {
  const a = m * L / 6, b = m * L / 420;
  return [[2 * a, 0, 0, a, 0, 0], [0, 156 * b, 22 * L * b, 0, 54 * b, -13 * L * b], [0, 22 * L * b, 4 * L * L * b, 0, 13 * L * b, -3 * L * L * b],
          [a, 0, 0, 2 * a, 0, 0], [0, 54 * b, 13 * L * b, 0, 156 * b, -22 * L * b], [0, -13 * L * b, -3 * L * L * b, 0, -22 * L * b, 4 * L * L * b]];
}
function massMatrix(model, res) {
  const ndof = 3 * model.nodes.length, M = zeros(ndof, ndof);
  model.elems.forEach((_, e) => {
    const q = res.el[e], L = q.L, m = model.mbar[e];
    let ml;
    if (model.truss[e]) { const a = m * L / 6; ml = [[2 * a, 0, 0, a, 0, 0], [0, 2 * a, 0, 0, a, 0], [0, 0, 0, 0, 0, 0], [a, 0, 0, 2 * a, 0, 0], [0, a, 0, 0, 2 * a, 0], [0, 0, 0, 0, 0, 0]]; }
    else ml = massLocal(m, L);
    const mg = mul(tr(q.T), mul(ml, q.T));
    for (let a = 0; a < 6; a++) for (let b = 0; b < 6; b++) M[q.dof[a]][q.dof[b]] += mg[a][b];
  });
  model.jointMass.forEach((mj, n) => { M[3 * n][3 * n] += mj / 1000; M[3 * n + 1][3 * n + 1] += mj / 1000; });
  return M;
}
function modal(model, res, nModes = 6) {
  const M = massMatrix(model, res), f = res.free;
  const Kff = res.Kff.map(r => Float64Array.from(r)), Mff = sub(M, f);
  const n = f.length;
  for (let i = 0; i < n; i++) for (let j = i + 1; j < n; j++) {
    let a = (Kff[i][j] + Kff[j][i]) / 2; Kff[i][j] = Kff[j][i] = a;
    a = (Mff[i][j] + Mff[j][i]) / 2; Mff[i][j] = Mff[j][i] = a;
  }
  const { vals, vecs } = geneig(Kff, Mff);
  const omegaAll = vals.map(v => Math.sqrt(Math.max(v, 0)));
  const nm = Math.min(Math.max(1, Math.round(nModes)), n);
  const ndof = M.length;
  const Phi = [];
  for (let k = 0; k < nm; k++) { const v = new Float64Array(ndof); f.forEach((d, i) => v[d] = vecs[k][i]); Phi.push(v); }
  const rX = f.map(d => d % 3 === 0 ? 1 : 0), rY = f.map(d => d % 3 === 1 ? 1 : 0);
  const MrX = matVec(Mff, rX), MrY = matVec(Mff, rY);
  const dot = (a, b) => a.reduce((s, v, i) => s + v * b[i], 0);
  const mX = dot(rX, MrX), mY = dot(rY, MrY);
  const effX = [], effY = [];
  for (let k = 0; k < nm; k++) { const LX = dot(vecs[k], MrX), LY = dot(vecs[k], MrY); effX.push(mX > 0 ? LX * LX / mX : 0); effY.push(mY > 0 ? LY * LY / mY : 0); }
  const omega = omegaAll.slice(0, nm);
  return { omega, f: omega.map(w => w / (2 * Math.PI)), T: omega.map(w => 2 * Math.PI / w), Phi, effX, effY, omegaAll, M, Mff, Kff, free: f, massX: mX, massY: mY };
}
function timefun(name, t, td, freq) {
  switch (name) {
    case "Half-sine pulse (vehicle impact)": return t <= td ? Math.sin(Math.PI * t / td) : 0;
    case "Rectangular pulse": return t <= td ? 1 : 0;
    case "Triangular pulse (blast)": return t <= td ? 1 - t / td : 0;
    case "Step (suddenly applied)": return 1;
    case "Ramp to constant": return Math.min(t / td, 1);
    case "Harmonic sin(2 pi f t)": return Math.sin(2 * Math.PI * freq * t);
    default: throw new Error(`Unknown time function "${name}".`);
  }
}
// synthetic earthquake shape (Kanai-Tajimi amplitudes, random phases, envelope), peak 1. Seeded.
function groundMotion(t, seed = 7) {
  let s = seed >>> 0;
  const rnd = () => { s = (s + 0x6D2B79F5) >>> 0; let z = s; z = Math.imul(z ^ (z >>> 15), z | 1); z ^= z + Math.imul(z ^ (z >>> 7), z | 61); return ((z ^ (z >>> 14)) >>> 0) / 4294967296; };
  const fk = Array.from({ length: 80 }, (_, k) => 0.3 + (15 - 0.3) * k / 79), ph = fk.map(() => 2 * Math.PI * rnd());
  const fg = 2.5, zg = 0.6;
  const Sk = fk.map(f => { const r = f / fg; return (1 + 4 * zg * zg * r * r) / ((1 - r * r) ** 2 + 4 * zg * zg * r * r); });
  const Td = Math.max(t[t.length - 1], 1e-6), t1 = 0.12 * Td, t2 = 0.45 * Td;
  const ag = t.map(tt => {
    let x = 0; for (let k = 0; k < 80; k++) x += Math.sqrt(Sk[k]) * Math.sin(2 * Math.PI * fk[k] * tt + ph[k]);
    const env = tt < t1 ? (tt / t1) ** 2 : tt <= t2 ? 1 : Math.exp(-4 * (tt - t2) / (Td - t2));
    return env * x;
  });
  const mx = Math.max(...ag.map(Math.abs)) + 1e-300;
  return ag.map(v => v / mx);
}
function newmark(Mff, Cff, Kff, Fp, ft, dt) {
  const g = 0.5, b = 0.25, n = Kff.length, nt = ft.length;
  const c1 = 1 / (b * dt * dt), c2 = 1 / (b * dt), c3 = 1 / (2 * b) - 1, c4 = g / (b * dt), c5 = g / b - 1, c6 = dt * (g / (2 * b) - 1);
  const Kh = Kff.map((r, i) => r.map((v, j) => v + c4 * Cff[i][j] + c1 * Mff[i][j]));
  const LUh = luFactor(Kh), LUm = luFactor(Mff);
  const U = [new Float64Array(n)];
  let u = new Float64Array(n), v = new Float64Array(n), a = luSolve(LUm, Fp.map(x => x * ft[0]));
  const w1 = new Float64Array(n), w2 = new Float64Array(n);
  for (let i = 0; i < nt - 1; i++) {
    for (let k = 0; k < n; k++) { w1[k] = c1 * u[k] + c2 * v[k] + c3 * a[k]; w2[k] = c4 * u[k] + c5 * v[k] + c6 * a[k]; }
    const m1 = matVec(Mff, w1), m2 = matVec(Cff, w2), rhs = new Float64Array(n);
    for (let k = 0; k < n; k++) rhs[k] = Fp[k] * ft[i + 1] + m1[k] + m2[k];
    const u1 = luSolve(LUh, rhs), a1 = new Float64Array(n), v1 = new Float64Array(n);
    for (let k = 0; k < n; k++) { a1[k] = c1 * (u1[k] - u[k]) - c2 * v[k] - c3 * a[k]; v1[k] = v[k] + dt * ((1 - g) * a[k] + g * a1[k]); }
    U.push(u1); u = u1; v = v1; a = a1;
  }
  return U;
}
// o: {zeta, source, node, dir, P0, func, td, freq, PGA, Tend, dt, monNode, monDir}
function dynamic(model, res, o, md) {
  md = md || modal(model, res, 6);
  const f = res.free, ndof = res.U.length, Mff = md.Mff, Kff = md.Kff;
  const w = md.omegaAll.filter(x => x > 1e-9), z = o.zeta;
  let a0, a1;
  if (w.length >= 2) { a0 = 2 * z * w[0] * w[1] / (w[0] + w[1]); a1 = 2 * z / (w[0] + w[1]); } else { a0 = 2 * z * w[0]; a1 = 0; }
  const Cff = Mff.map((r, i) => r.map((v, j) => a0 * v + a1 * Kff[i][j]));
  const T1 = 2 * Math.PI / w[0], Tk = 2 * Math.PI / w[Math.min(6, w.length) - 1];
  const isEQ = o.source.startsWith("Ground");
  let dt = o.dt || 0;
  if (dt <= 0) {
    const c = [T1 / 40, Tk / 20];
    if (!isEQ && ["Half-sine pulse (vehicle impact)", "Rectangular pulse", "Triangular pulse (blast)", "Ramp to constant"].includes(o.func)) c.push(o.td / 40);
    if (!isEQ && o.func === "Harmonic sin(2 pi f t)") c.push(1 / (40 * o.freq));
    if (isEQ) c.push(0.005);
    dt = Math.max(Math.min(...c), o.Tend / 20000);
  }
  const nt = Math.floor(o.Tend / dt + 1e-9) + 1, t = Array.from({ length: nt }, (_, i) => i * dt);
  let Fp = new Float64Array(ndof), ft, wfac = new Float64Array(nt), src;
  if (o.source === "Joint force x f(t)") {
    Fp[3 * o.node + (o.dir === "Y" ? 1 : 0)] = o.P0;
    ft = t.map(x => timefun(o.func, x, o.td, o.freq));
    src = `P0 = ${o.P0.toFixed(1)} kN at ${model.names[o.node]} in ${o.dir}, ${o.func}`;
  } else if (o.source === "Static load case x f(t)") {
    Fp = Float64Array.from(res.F);
    ft = t.map(x => timefun(o.func, x, o.td, o.freq)); wfac = Float64Array.from(ft);
    src = `static load case x f(t), ${o.func}`;
  } else {
    const rX = Float64Array.from({ length: ndof }, (_, d) => d % 3 === 0 ? 1 : 0);
    Fp = matVec(md.M, rX).map(v => -v * o.PGA * 9.81);
    ft = groundMotion(t, 7);
    src = `synthetic earthquake, PGA = ${o.PGA.toFixed(2)} g, X direction`;
  }
  if (!isEQ && ["Rectangular pulse", "Step (suddenly applied)"].includes(o.func)) ft[0] = 1;
  const Fpf = f.map(d => Fp[d]);
  const Uf = newmark(Mff, Cff, Kff, Fpf, ft, dt);
  const U = Uf.map(uf => { const u = new Float64Array(ndof); f.forEach((d, k) => u[d] = uf[k]); return u; });
  const monDof = 3 * o.monNode + (o.monDir === "Y" ? 1 : 0);
  const um = U.map(u => u[monDof]);
  let ip = 0; um.forEach((v, i) => { if (Math.abs(v) > Math.abs(um[ip])) ip = i; });
  const ustf = luSolve(luFactor(Kff), Fpf), ust = new Float64Array(ndof); f.forEach((d, k) => ust[d] = ustf[k]);
  const ustm = ust[monDof] * Math.max(...ft.map(Math.abs));
  const DAF = Math.abs(um[ip]) / Math.max(Math.abs(ustm), 1e-300);
  const sd = res.supDof, Vb = new Float64Array(nt), Vy = new Float64Array(nt);
  for (let k = 0; k < nt; k++) for (const d of sd) {
    let r;
    if (!isFinite(model.ks)) { let s = 0; const row = res.K[d], u = U[k]; for (let j = 0; j < ndof; j++) s += row[j] * u[j]; r = s - Fp[d] * ft[k]; }
    else r = -res.Ksp[d] * U[k][d];
    if (d % 3 === 0) Vb[k] += r; else if (d % 3 === 1) Vy[k] += r;
  }
  const nE = model.elems.length, peakN = [], peakM = [], peakUtil = [], tUtil = [], peakNc = [];
  for (let e = 0; e < nE; e++) {
    const q = res.el[e], L = q.L;
    let pu = 0, pn = 0, pm = 0, tu = 0, pc = 0;
    for (let k = 0; k < nt; k++) {
      const Q = mv(q.k, mv(q.T, q.dof.map(x => U[k][x]))).map((v, a) => v + q.FEF[a] * wfac[k]);
      const Mmid = -Q[2] + Q[1] * L / 2 + model.wloc[e][1] * wfac[k] * L * L / 8;
      const Ma = Math.max(Math.abs(Q[2]), Math.abs(Q[5]), Math.abs(Mmid)), Na = Math.max(Math.abs(Q[0]), Math.abs(Q[3]));
      const ut = (Na / model.A[e] + Ma / model.S[e]) / model.fy;
      if (ut > pu) { pu = ut; tu = t[k]; }
      pn = Math.max(pn, Na); pm = Math.max(pm, Ma); pc = Math.max(pc, (Q[0] - Q[3]) / 2);
    }
    peakN.push(pn); peakM.push(pm); peakUtil.push(pu); tUtil.push(tu); peakNc.push(pc);
  }
  return { t, dt, ft, U, um, peak: Math.abs(um[ip]), tpeak: t[ip], ust: ustm, DAF, Vb, Vy, peakN, peakM, peakUtil, tUtil, peakNc,
           a0, a1, zeta: z, T1, f1: 1 / T1, wfac, Fp, src, isEQ, monDof };
}
// elastic vehicle impact: frame stiffness at the impact point in series with the crush stiffness
function vehiclePulse(model, res, node, dir, massKg, speedKmh, kv) {
  const dof = 3 * node + (dir === "Y" ? 1 : 0);
  const k = res.free.indexOf(dof);
  if (k < 0) throw new Error("The loaded joint is restrained in that direction: choose a free joint.");
  if (!(kv > 0)) throw new Error("Vehicle crush stiffness must be > 0.");
  const e = new Float64Array(res.free.length); e[k] = 1;
  const u = luSolve(res.LU, e);
  const Kd = 1 / u[k], ke = 1 / (1 / kv + 1 / Kd), m = massKg / 1000, v = speedKmh / 3.6;
  return { Kd, ke, m, v, P0: v * Math.sqrt(m * ke), td: Math.PI * Math.sqrt(m / ke), KE: 0.5 * m * v * v };
}

// ---------------------------------------------------------------- studies
function compare(p) {
  const cfg = [["Bare frame", [0, 0, 0, 0]], ["Single brace BD", [0, 1, 0, 0]], ["X-brace BD+CE", [0, 1, 1, 0]],
               ["End diagonals AC+DF", [1, 0, 0, 1]], ["All four diagonals", [1, 1, 1, 1]]];
  const rows = cfg.map(([name, b]) => {
    const q = clone(p); q.structure = "Braced pipe frame (sketch)"; q.braces = b.map(Boolean);
    const r = solve(buildModel(q));
    return { name, uTop: r.uTop, Klat: r.Klat, totalMass: r.totalMass, maxUtil: r.maxUtil, maxBuck: r.maxBuck, driftOK: r.driftOK };
  });
  rows.forEach(r => { r.addedMass = r.totalMass - rows[0].totalMass; r.gain = r.Klat / rows[0].Klat; r.eff = r === rows[0] ? NaN : (r.Klat - rows[0].Klat) / r.addedMass; });
  return { rows, driftAllow: p.H / p.driftLimit };
}
function sweepValues(p, name) {
  switch (name) {
    case "Main pipe wall thickness": return { x: range(3, 15, 1).filter(v => v < 0.5 * p.mainDo * 1e3), xlabel: "Main pipe wall thickness t (mm)" };
    case "Main pipe outer diameter": return { x: [88.9, 114.3, 141.3, 168.3, 219.1, 273.1, 323.9].filter(v => v > 2 * p.mainT * 1e3 + 1), xlabel: "Main pipe outer diameter Do (mm)" };
    case "Brace outer diameter": return { x: [48.3, 60.3, 73.0, 88.9, 101.6, 114.3, 141.3, 168.3].filter(v => v > 2 * p.braceT * 1e3 + 1), xlabel: "Brace outer diameter Do (mm)" };
    case "Support spring stiffness": return { x: Array.from({ length: 17 }, (_, k) => 10 ** (3 + k * 0.25)), xlabel: "Support spring stiffness ks (kN/m)", logx: true };
    case "Elastic modulus E": return { x: range(50, 250, 25), xlabel: "Elastic modulus E (GPa)" };
    case "Load factor": return { x: range(0.25, 3, 0.25), xlabel: "Load factor (x all applied loads)" };
    default: throw new Error(`Unknown sweep parameter "${name}".`);
  }
}
function range(a, b, s) { const r = []; for (let k = 0; a + k * s <= b + 1e-9; k++) r.push(+(a + k * s).toFixed(10)); return r; }
function setParam(p, name, v) {
  const q = clone(p);
  switch (name) {
    case "Main pipe wall thickness": q.mainT = v / 1e3; break;
    case "Main pipe outer diameter": q.mainDo = v / 1e3; break;
    case "Brace outer diameter": q.braceDo = v / 1e3; break;
    case "Support spring stiffness": q.supportMode = "Flexible (springs)"; q.ks = v; break;
    case "Elastic modulus E": q.E = v * 1e6; break;
    case "Load factor":
      q.loadTable.forEach(r => { for (let k = 1; k < 4; k++) r[k] *= v; });
      q.memLoadTable.forEach(r => r[2] *= v);
      q.custom.jloads.forEach(r => { for (let k = 1; k < 4; k++) r[k] = (+r[k] || 0) * v; });
      q.custom.mloads.forEach(r => r[2] = (+r[2] || 0) * v);
      break;
  }
  return q;
}
function sweep(p, name) {
  const S = sweepValues(p, name);
  S.name = name; S.note = ""; S.isCustom = isCustomP(p);
  const m0 = buildModel(p);
  if (name === "Brace outer diameter" && !m0.etype.includes(2)) S.note = 'This structure has no "Brace pipe" members, so the brace diameter does not change the results.';
  if (name === "Load factor" && p.selfWeight) S.note = "The load factor scales the joint and member loads; the self-weight is not scaled.";
  Object.assign(S, { uMax: [], uTop: [], Klat: [], util: [], buck: [], f1: [], uBare: [], KBare: [] });
  for (const xv of S.x) {
    const q = setParam(p, name, xv), m = buildModel(q), r = solve(m);
    let um = 0; for (let n = 0; n < m.nodes.length; n++) um = Math.max(um, Math.hypot(r.U[3 * n], r.U[3 * n + 1]));
    S.uMax.push(um); S.uTop.push(r.uTop); S.Klat.push(r.Klat); S.util.push(r.maxUtil); S.buck.push(r.maxBuck);
    let f1 = NaN; try { f1 = modal(m, r, 1).f[0]; } catch (err) { /* no free mass */ }
    S.f1.push(f1);
    if (!S.isCustom) { const q0 = clone(q); q0.braces = [false, false, false, false]; const r0 = solve(buildModel(q0)); S.uBare.push(r0.uTop); S.KBare.push(r0.Klat); }
  }
  S.iBest = S.uMax.indexOf(Math.min(...S.uMax));
  return S;
}

// ---------------------------------------------------------------- 3-D frame (6 DOF per joint)
// Port of pf3_build / pf3_element / pf3_solve in PipeFrameAdvanced.m: the sketch frame at Z = 0 (front)
// and Z = W (back), optionally tied (C-C', D-D') and braced in plan (C-D', D-C') and in the end planes (B-C', E-D').
function build3D(p) {
  const q = clone(p); q.structure = "Braced pipe frame (sketch)";
  if (!(p.W3 > 0) || !(p.nu > -1 && p.nu < 0.5)) throw new Error("3-D inputs: W must be positive and -1 < ν < 0.5.");
  const m2 = buildModel(q), n = m2.nodes.length;
  const nodes = m2.nodes.map(xy => [xy[0], xy[1], 0]).concat(m2.nodes.map(xy => [xy[0], xy[1], p.W3]));
  const names = m2.names.concat(m2.names.map(s => s + "′"));
  const elems = m2.elems.map(e => e.slice()).concat(m2.elems.map(e => [e[0] + n, e[1] + n]));
  const enames = m2.enames.concat(m2.enames.map(s => s.split("").map(ch => ch + "′").join("")));   // back frame: B′C′ (MATLAB's BC' clashes with brace B-C')
  const etype = m2.etype.concat(m2.etype), truss = m2.truss.concat(m2.truss);
  const A = m2.A.concat(m2.A), I = m2.I.concat(m2.I), S = m2.S.concat(m2.S);
  const extra = [];                                   // [i, j, name, type]  type 3 = tie
  if (p.ties3) extra.push([2, 2 + n, "CC′", 3], [3, 3 + n, "DD′", 3]);
  if (p.planBrace3) extra.push([2, 3 + n, "CD′", 2], [3, 2 + n, "DC′", 2]);
  if (p.sideBrace3) extra.push([1, 2 + n, "BC′", 2], [4, 3 + n, "ED′", 2]);
  for (const [i, j, nm, t] of extra) {
    const sec = t === 2 ? m2.braceSec : m2.mainSec;
    elems.push([i, j]); enames.push(nm); etype.push(t);
    A.push(sec.A); I.push(sec.I); S.push(sec.S);
    truss.push(t === 2 && String(p.braceType).toLowerCase() === "pinned");
  }
  const support = [];
  for (let k = 0; k < n; k++) {
    const s = m2.support[k];
    support[k] = s.every(v => v) ? [1, 1, 1, 1, 1, 1] : s.some(v => v) ? [s[0], s[1], 1, 1, 1, s[2]] : [0, 0, 0, 0, 0, 0];
    support[k + n] = support[k].slice();
  }
  const loads = nodes.map(() => [0, 0, 0, 0, 0, 0]);
  for (let k = 0; k < n; k++) {
    const l = m2.loads[k];
    loads[k][0] = l[0]; loads[k][1] = l[1]; loads[k][5] = l[2];
    if (p.loadBoth3) { loads[k + n][0] = l[0]; loads[k + n][1] = l[1]; loads[k + n][5] = l[2]; }
  }
  const fzN = Math.round(p.FzNode3) - 1;
  if (fzN < 0 || fzN >= n) throw new Error("3-D inputs: choose the joint that receives Fz.");
  loads[fzN][2] += +p.Fz3 || 0;
  return { nodes, names, elems, enames, etype, truss, A, I, S, J: I.map(v => 2 * v),
           E: p.E, G: p.E / (2 * (1 + p.nu)), fy: p.fy, rho: p.rho, Kbuck: p.Kbuck,
           support, loads, ks: m2.ks, kth: m2.kth, nBase: n, FzNode: fzN, Fz: +p.Fz3 || 0 };
}
function element3D(E, G, A, Iy, Iz, J, L, isTruss) {
  const k = zeros(12, 12);
  const put = (idx, M) => idx.forEach((a, r) => idx.forEach((b, c) => k[a][b] += M[r][c]));
  const ea = E * A / L; put([0, 6], [[ea, -ea], [-ea, ea]]);
  if (isTruss) return k;
  const gj = G * J / L; put([3, 9], [[gj, -gj], [-gj, gj]]);
  const z = E * Iz / L ** 3, y = E * Iy / L ** 3, L2 = L * L;
  put([1, 5, 7, 11], [[12 * z, 6 * L * z, -12 * z, 6 * L * z], [6 * L * z, 4 * L2 * z, -6 * L * z, 2 * L2 * z],
                      [-12 * z, -6 * L * z, 12 * z, -6 * L * z], [6 * L * z, 2 * L2 * z, -6 * L * z, 4 * L2 * z]]);   // x-y bending (v, θz)
  put([2, 4, 8, 10], [[12 * y, -6 * L * y, -12 * y, -6 * L * y], [-6 * L * y, 4 * L2 * y, 6 * L * y, 2 * L2 * y],
                      [-12 * y, 6 * L * y, 12 * y, 6 * L * y], [-6 * L * y, 2 * L2 * y, 6 * L * y, 4 * L2 * y]]);   // x-z bending (w, θy)
  return k;
}
const cross3 = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const norm3 = a => Math.hypot(a[0], a[1], a[2]);
function solve3D(m) {
  const nN = m.nodes.length, nE = m.elems.length, nd = 6 * nN;
  const K = zeros(nd, nd), el = [];
  for (let e = 0; e < nE; e++) {
    const [i, j] = m.elems[e], d = [0, 1, 2].map(c => m.nodes[j][c] - m.nodes[i][c]), L = norm3(d), ex = d.map(v => v / L);
    const ref = Math.abs(ex[1]) > 0.999 ? [1, 0, 0] : [0, 1, 0];
    let ez = cross3(ex, ref); const nz = norm3(ez); ez = ez.map(v => v / nz);
    const ey = cross3(ez, ex), lam = [ex, ey, ez];
    const k = element3D(m.E, m.G, m.A[e], m.I[e], m.I[e], m.J[e], L, m.truss[e]);
    const T = Array.from({ length: 12 }, () => new Array(12).fill(0));    // plain arrays: tr() needs Array.map
    for (let b = 0; b < 4; b++) for (let r = 0; r < 3; r++) for (let c = 0; c < 3; c++) T[3 * b + r][3 * b + c] = lam[r][c];
    const kg = mul(tr(T), mul(k, T));
    const dof = [0, 1, 2, 3, 4, 5].map(a => 6 * i + a).concat([0, 1, 2, 3, 4, 5].map(a => 6 * j + a));
    for (let a = 0; a < 12; a++) for (let b = 0; b < 12; b++) K[dof[a]][dof[b]] += kg[a][b];
    el.push({ i, j, L, k, T, lam, dof });
  }
  const F = new Float64Array(nd);
  m.loads.forEach((l, n) => l.forEach((v, c) => F[6 * n + c] = v));
  const supDof = [];
  m.support.forEach((s, n) => s.forEach((v, c) => { if (v) supDof.push(6 * n + c); }));
  const Kt = K.map(r => Float64Array.from(r)), fixed = new Set();
  if (!isFinite(m.ks)) supDof.forEach(d => fixed.add(d));
  else supDof.forEach(d => { Kt[d][d] += d % 6 >= 3 ? m.kth : m.ks; });
  let maxK = 0;
  for (const r of Kt) for (const v of r) maxK = Math.max(maxK, Math.abs(v));
  for (let d = 0; d < nd; d++) if (d % 6 >= 3 && Kt[d].every(v => Math.abs(v) < 1e-12 * maxK)) fixed.add(d);   // rotation touched only by pin-ended members
  const free = [];
  for (let d = 0; d < nd; d++) if (!fixed.has(d)) free.push(d);
  const LU = luFactor(sub(Kt, free));
  if (LU.ratio < 1e-12) throw new Error("3-D stiffness matrix is singular: the 3-D structure is unstable. Add ties or braces between the two frames.");
  const Uf = luSolve(LU, free.map(d => F[d])), U = new Float64Array(nd);
  free.forEach((d, k) => U[d] = Uf[k]);
  const KU = matVec(K, U), R = new Float64Array(nd);
  supDof.forEach(d => R[d] = KU[d] - F[d]);
  const N = [], Mi = [], Mj = [], sig = [], util = [], Pcr = [], buck = [], mass = [];
  for (let e = 0; e < nE; e++) {
    const E = el[e], qe = mv(E.k, mv(E.T, E.dof.map(x => U[x])));
    N.push(qe[6]); Mi.push(Math.hypot(qe[4], qe[5])); Mj.push(Math.hypot(qe[10], qe[11]));
    sig.push(Math.abs(qe[6]) / m.A[e] + Math.max(Mi[e], Mj[e]) / m.S[e]); util.push(sig[e] / m.fy);
    Pcr.push(Math.PI ** 2 * m.E * m.I[e] / (m.Kbuck * E.L) ** 2); buck.push(Math.max(-qe[6], 0) / Pcr[e]);
    mass.push(m.rho * m.A[e] * E.L);
  }
  const eq = [0, 0, 0];
  for (let n = 0; n < nN; n++) for (let c = 0; c < 3; c++) eq[c] += F[6 * n + c] + R[6 * n + c];
  const mag = m.nodes.map((_, n) => Math.hypot(U[6 * n], U[6 * n + 1], U[6 * n + 2]));
  const iD = mag.indexOf(Math.max(...mag)), iu = util.indexOf(Math.max(...util)), ib = buck.indexOf(Math.max(...buck));
  return { U, R, F, el, N, Mi, Mj, sig, util, Pcr, buck, mass, totalMass: mass.reduce((a, b) => a + b, 0), eq,
           maxDisp: mag[iD], maxDispNode: m.names[iD], iMaxDisp: iD, maxUtil: util[iu], maxUtilMember: m.enames[iu], iMaxUtil: iu,
           maxBuck: buck[ib], maxBuckMember: m.enames[ib], iMaxBuck: ib, free };
}
// deformed shape of 3-D member e: global points [x, y, z], displacements scaled by sc and load factor lf
function memberShape3D(m, r, e, sc, lf = 1, nPts = 24) {
  const q = r.el[e], d = mv(q.T, q.dof.map(x => r.U[x])).map(v => v * lf), L = q.L, P0 = m.nodes[q.i], pts = [];
  for (let k = 0; k <= nPts; k++) {
    const xi = k / nPts, N1 = 1 - 3 * xi * xi + 2 * xi ** 3, N2 = xi - 2 * xi * xi + xi ** 3, N3 = 3 * xi * xi - 2 * xi ** 3, N4 = -xi * xi + xi ** 3;
    const u = (1 - xi) * d[0] + xi * d[6];
    const v = m.truss[e] ? (1 - xi) * d[1] + xi * d[7] : N1 * d[1] + L * N2 * d[5] + N3 * d[7] + L * N4 * d[11];
    const w = m.truss[e] ? (1 - xi) * d[2] + xi * d[8] : N1 * d[2] - L * N2 * d[4] + N3 * d[8] - L * N4 * d[10];
    const loc = [xi * L + sc * u, sc * v, sc * w];
    pts.push([0, 1, 2].map(c => P0[c] + q.lam[0][c] * loc[0] + q.lam[1][c] * loc[1] + q.lam[2][c] * loc[2]));
  }
  return pts;
}

return { PIPES, MATS, CONTENTS, SUPPORTS, LOAD_DIRS, TIME_FUNS, SWEEPS, TEMPLATES,
         defaults, template, section, buildModel, solve, internal, memberShape, maxDefl, modal, dynamic, vehiclePulse,
         compare, sweep, clone, isCustomP, build3D, solve3D, memberShape3D };
})();
if (typeof module !== "undefined") module.exports = PF;
