#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { TextDecoder } = require("node:util");

const HELP_TEXT = `moonbit-optics CLI (Pure MoonBit Sequential 3D Optical Ray-Tracing & Lens Design Engine)

Usage:
  node tools/optics.cjs --help
  node tools/optics.cjs analyze <lens.zmx|-> [--stdin]
  node tools/optics.cjs lsa <lens.zmx|-> [--stdin]
  node tools/optics.cjs field-curves <lens.zmx|-> [--stdin]
  node tools/optics.cjs encircled-energy <lens.zmx> [field_idx]
  node tools/optics.cjs poly-mtf <lens.zmx> [field_idx]
  node tools/optics.cjs gaussian <lens.zmx> <waist_mm> [waist_z_mm] [m2]
  node tools/optics.cjs transmission <lens.zmx> [--mgf2|--bbar]
  node tools/optics.cjs through-focus <lens.zmx> <freq_lpmm> <half_span_mm>
  node tools/optics.cjs tolerance <lens.zmx> [--precision]
  node tools/optics.cjs mc-tolerance <lens.zmx> [--precision] [trials]
  node tools/optics.cjs optimize <lens.zmx> [target_efl_mm]
  node tools/optics.cjs diff <baseline.zmx> <candidate.zmx> [max_efl_drift_mm] [max_rms_increase_mm]
  node tools/optics.cjs layout <lens.zmx> [output.svg]
  node tools/optics.cjs spot <lens.zmx> [output.svg]
  node tools/optics.cjs report <lens.zmx> [output.html]

Input encoding:
  Strict UTF-8 (optional UTF-8 BOM) or Zemax OpticStudio UTF-16 LE/BE with BOM.
  Invalid/malformed byte sequences exit 2.
  Pass '--stdin' with '-' as input path to stream a .zmx prescription from stdin.

Exit codes:
  0  Solved and physically certified (or diff/render succeeded)
  2  Usage, file/stdin/stdout I/O, UTF-8 decoding, or Zemax input/validation error
  3  Optical conservation audit failed or CI regression diff failed
`;

function loadCore() {
  const root = path.resolve(__dirname, "..");
  const candidates = [
    path.join(root, "_build", "js", "release", "build", "js", "js.js"),
    path.join(root, "_build", "js", "debug", "build", "js", "js.js"),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return require(p);
    }
  }
  console.error(
    "Compiled MoonBit JS bundle not found. Run: moon build --target js --release"
  );
  process.exit(2);
}

function decodeZmxBytesStrict(raw, label) {
  // Support native Zemax OpticStudio UTF-16 LE (FF FE) and UTF-16 BE (FE FF) files with BOM
  if (raw.length >= 2 && raw[0] === 0xff && raw[1] === 0xfe) {
    if (raw.length % 2 !== 0) {
      console.error(`Invalid UTF-16LE byte length in ${label}`);
      process.exit(2);
    }
    try {
      const text = new TextDecoder("utf-16le", { fatal: true }).decode(
        raw.subarray(2)
      );
      if (text.includes("\u0000")) {
        console.error(`Unexpected NUL code unit in UTF-16LE ${label}`);
        process.exit(2);
      }
      return text;
    } catch (err) {
      console.error(`Invalid UTF-16LE in ${label}: ${err.message}`);
      process.exit(2);
    }
  }
  if (raw.length >= 2 && raw[0] === 0xfe && raw[1] === 0xff) {
    if (raw.length % 2 !== 0) {
      console.error(`Invalid UTF-16BE byte length in ${label}`);
      process.exit(2);
    }
    try {
      const text = new TextDecoder("utf-16be", { fatal: true }).decode(
        raw.subarray(2)
      );
      if (text.includes("\u0000")) {
        console.error(`Unexpected NUL code unit in UTF-16BE ${label}`);
        process.exit(2);
      }
      return text;
    } catch (err) {
      console.error(`Invalid UTF-16BE in ${label}: ${err.message}`);
      process.exit(2);
    }
  }
  try {
    return new TextDecoder("utf-8", { fatal: true }).decode(raw);
  } catch (err) {
    console.error(`Invalid UTF-8 in ${label}: ${err.message}`);
    process.exit(2);
  }
}

function readInputText(filePath, allowStdin) {
  if (allowStdin && filePath === "-") {
    try {
      const raw = fs.readFileSync(0);
      return decodeZmxBytesStrict(raw, "stdin");
    } catch (err) {
      console.error(`Failed to read stdin: ${err.message}`);
      process.exit(2);
    }
  }
  let raw;
  try {
    raw = fs.readFileSync(filePath);
  } catch (err) {
    console.error(`Failed to read file '${filePath}': ${err.message}`);
    process.exit(2);
  }
  return decodeZmxBytesStrict(raw, `'${filePath}'`);
}

function writeOut(text, outPath, exitCode) {
  if (outPath) {
    try {
      fs.writeFileSync(outPath, text, "utf8");
    } catch (err) {
      console.error(`Failed to write '${outPath}': ${err.message}`);
      process.exit(2);
    }
    process.exit(exitCode);
  } else {
    process.stdout.on("error", (err) => {
      console.error(`stdout: ${err.message}`);
      process.exit(2);
    });
    process.stdout.write(text, () => process.exit(exitCode));
  }
}

function main() {
  const rawArgv = process.argv.slice(2);
  if (
    rawArgv.length === 0 ||
    (rawArgv.length === 1 && (rawArgv[0] === "--help" || rawArgv[0] === "-h"))
  ) {
    writeOut(HELP_TEXT, null, 0);
    return;
  }

  const useStdin = rawArgv.includes("--stdin");
  const precision = rawArgv.includes("--precision");
  const mgf2 = rawArgv.includes("--mgf2");
  const bbar = rawArgv.includes("--bbar");
  const argv = rawArgv.filter(
    (a) => a !== "--stdin" && a !== "--precision" && a !== "--mgf2" && a !== "--bbar"
  );

  if (argv.length < 2) {
    console.error("Missing command or .zmx path. Use --help.");
    process.exit(2);
  }

  const cmd = argv[0];
  const core = loadCore();
  const zmxText = readInputText(argv[1], useStdin);

  if (cmd === "analyze") {
    const resStr = core.analyze_zmx_json(zmxText);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.snapshot.audit.certified ? 0 : 3;
    writeOut(resStr + "\n", null, code);
  } else if (cmd === "lsa") {
    const resStr = core.lsa_zmx_json(zmxText);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "field-curves") {
    const resStr = core.field_curves_zmx_json(zmxText);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "encircled-energy") {
    const fidx = argv.length >= 3 ? Number(argv[2]) : 0;
    if (!Number.isInteger(fidx) || fidx < 0) {
      console.error("field_idx must be a non-negative integer");
      process.exit(2);
    }
    const resStr = core.encircled_energy_zmx_json(zmxText, fidx);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "poly-mtf") {
    const fidx = argv.length >= 3 ? Number(argv[2]) : 0;
    if (!Number.isInteger(fidx) || fidx < 0) {
      console.error("field_idx must be a non-negative integer");
      process.exit(2);
    }
    const resStr = core.poly_mtf_zmx_json(zmxText, fidx);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "gaussian") {
    if (argv.length < 3) {
      console.error("Usage: gaussian <lens.zmx> <waist_mm> [waist_z_mm] [m2]");
      process.exit(2);
    }
    const waist = Number(argv[2]);
    const waistZ = argv.length >= 4 ? Number(argv[3]) : 0.0;
    const m2 = argv.length >= 5 ? Number(argv[4]) : 1.0;
    if (!Number.isFinite(waist) || waist <= 0 || !Number.isFinite(waistZ) || !Number.isFinite(m2) || m2 < 1.0) {
      console.error("waist_mm must be > 0, waist_z_mm finite, and m2 >= 1.0");
      process.exit(2);
    }
    const resStr = core.gaussian_zmx_json(zmxText, waist, waistZ, m2);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "transmission") {
    const resStr = bbar
      ? core.transmission_bbar_zmx_json(zmxText)
      : core.transmission_zmx_json(zmxText, mgf2);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "through-focus") {
    if (argv.length < 4) {
      console.error("Usage: through-focus <lens.zmx> <freq_lpmm> <half_span_mm>");
      process.exit(2);
    }
    const freq = Number(argv[2]);
    const span = Number(argv[3]);
    if (!Number.isFinite(freq) || freq <= 0 || !Number.isFinite(span) || span <= 0) {
      console.error("freq_lpmm and half_span_mm must be positive finite numbers");
      process.exit(2);
    }
    const resStr = core.through_focus_zmx_json(zmxText, freq, span);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "tolerance") {
    const resStr = core.tolerance_zmx_json(zmxText, precision);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "mc-tolerance") {
    const trials = argv.length >= 3 ? Number(argv[2]) : 40;
    if (!Number.isInteger(trials) || trials < 5) {
      console.error("trials must be an integer >= 5");
      process.exit(2);
    }
    const resStr = core.mc_tolerance_zmx_json(zmxText, precision, trials);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "optimize") {
    const targetEfl = argv.length >= 3 ? Number(argv[2]) : 0.0;
    if (!Number.isFinite(targetEfl)) {
      console.error("target_efl_mm must be a finite number");
      process.exit(2);
    }
    const resStr = core.optimize_zmx_json(zmxText, targetEfl);
    const parsed = JSON.parse(resStr);
    writeOut(resStr + "\n", null, parsed.ok ? 0 : 2);
  } else if (cmd === "diff") {
    if (argv.length < 3) {
      console.error("Usage: diff <baseline.zmx> <candidate.zmx> [max_efl_drift_mm] [max_rms_increase_mm]");
      process.exit(2);
    }
    const candText = readInputText(argv[2], false);
    const maxEfl = argv.length >= 4 ? Number(argv[3]) : 0.5;
    const maxRms = argv.length >= 5 ? Number(argv[4]) : 0.005;
    const resStr = core.diff_zmx_json(zmxText, candText, maxEfl, maxRms);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.diff.passed ? 0 : 3;
    writeOut(resStr + "\n", null, code);
  } else if (cmd === "layout") {
    const res = core.render_layout_svg_from_zmx(zmxText);
    if (!res.startsWith("<svg")) {
      writeOut(res + "\n", null, 2);
      return;
    }
    writeOut(res, argv[2] || null, 0);
  } else if (cmd === "spot") {
    const res = core.render_spot_svg_from_zmx(zmxText);
    if (!res.startsWith("<svg")) {
      writeOut(res + "\n", null, 2);
      return;
    }
    writeOut(res, argv[2] || null, 0);
  } else if (cmd === "report") {
    const res = core.render_report_html_from_zmx(zmxText);
    if (!res.startsWith("<!DOCTYPE html>")) {
      writeOut(res + "\n", null, 2);
      return;
    }
    writeOut(res, argv[2] || null, 0);
  } else {
    console.error(`Unknown command '${cmd}'. Use --help.`);
    process.exit(2);
  }
}

main();
