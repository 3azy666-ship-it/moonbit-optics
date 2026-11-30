#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { TextDecoder } = require("node:util");

const HELP_TEXT = `moonbit-optics CLI (Pure MoonBit Sequential 3D Optical Ray-Tracing & Lens Design Engine)

Usage:
  node tools/optics.cjs --help
  node tools/optics.cjs analyze <lens.zmx>
  node tools/optics.cjs tolerance <lens.zmx> [--precision]
  node tools/optics.cjs optimize <lens.zmx> [target_efl_mm]
  node tools/optics.cjs diff <baseline.zmx> <candidate.zmx> [max_efl_drift_mm] [max_rms_increase_mm]
  node tools/optics.cjs layout <lens.zmx> [output.svg]
  node tools/optics.cjs spot <lens.zmx> [output.svg]
  node tools/optics.cjs report <lens.zmx> [output.html]

Exit codes:
  0  Solved and physically certified (or diff/render succeeded)
  2  Usage, file I/O, UTF-8 decoding, or Zemax input/validation error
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

function readUtf8Strict(filePath) {
  let raw;
  try {
    raw = fs.readFileSync(filePath);
  } catch (err) {
    console.error(`Failed to read file '${filePath}': ${err.message}`);
    process.exit(2);
  }
  try {
    return new TextDecoder("utf-8", { fatal: true }).decode(raw);
  } catch (err) {
    console.error(`Invalid UTF-8 in '${filePath}': ${err.message}`);
    process.exit(2);
  }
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
    process.stdout.write(text, () => process.exit(exitCode));
  }
}

function main() {
  const argv = process.argv.slice(2);
  if (argv.length === 0 || argv.includes("--help") || argv.includes("-h")) {
    writeOut(HELP_TEXT, null, 0);
    return;
  }
  const cmd = argv[0];
  if (argv.length < 2) {
    console.error(`Missing .zmx path for command '${cmd}'. Use --help.`);
    process.exit(2);
  }

  const core = loadCore();
  const zmxText = readUtf8Strict(argv[1]);

  if (cmd === "analyze") {
    const resStr = core.analyze_zmx_json(zmxText);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.snapshot.audit.certified ? 0 : 3;
    writeOut(resStr + "\n", null, code);
  } else if (cmd === "tolerance") {
    const precision = argv.includes("--precision");
    const resStr = core.tolerance_zmx_json(zmxText, precision);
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
    const candText = readUtf8Strict(argv[2]);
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
