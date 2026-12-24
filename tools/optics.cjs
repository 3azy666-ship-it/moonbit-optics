#!/usr/bin/env node
"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const { TextDecoder } = require("node:util");

const HELP_TEXT = `moonbit-optics CLI (Pure MoonBit Sequential 3D Optical Ray-Tracing & Lens Design Engine)

Usage:
  node tools/optics.cjs --help
  node tools/optics.cjs validate [--stdin] [--out <file> [--exclusive]] <lens.zmx | ->
  node tools/optics.cjs analyze [--stdin] [--out <file> [--exclusive]] <lens.zmx | ->
  node tools/optics.cjs lsa [--stdin] [--out <file> [--exclusive]] <lens.zmx | ->
  node tools/optics.cjs field-curves [--stdin] [--out <file> [--exclusive]] <lens.zmx | ->
  node tools/optics.cjs ray-fan [--stdin] [--out <file> [--exclusive]] <lens.zmx | -> [field_idx]
  node tools/optics.cjs encircled-energy [--stdin] [--out <file> [--exclusive]] <lens.zmx | -> [field_idx]
  node tools/optics.cjs poly-mtf [--stdin] [--out <file> [--exclusive]] <lens.zmx | -> [field_idx]
  node tools/optics.cjs gaussian [--stdin] [--out <file> [--exclusive]] <lens.zmx | -> <waist_mm> [waist_z_mm] [m2]
  node tools/optics.cjs transmission [--stdin] [--mgf2|--bbar] [--out <file> [--exclusive]] <lens.zmx | ->
  node tools/optics.cjs through-focus [--stdin] [--out <file> [--exclusive]] <lens.zmx | -> <freq_lpmm> <half_span_mm>
  node tools/optics.cjs tolerance [--stdin] [--precision] [--out <file> [--exclusive]] <lens.zmx | ->
  node tools/optics.cjs mc-tolerance [--stdin] [--precision] [--out <file> [--exclusive]] <lens.zmx | -> [trials] [seed] [spec_limit_rms_mm]
  node tools/optics.cjs optimize [--stdin] [--asphere] [--out <file> [--exclusive]] <lens.zmx | -> [target_efl_mm]
  node tools/optics.cjs diff [--out <file> [--exclusive]] <baseline.zmx> <candidate.zmx> [max_efl_drift_mm] [max_rms_increase_mm] [max_strehl_drop]
  node tools/optics.cjs layout [--stdin] [--exclusive] <lens.zmx | -> [output.svg]
  node tools/optics.cjs spot [--stdin] [--exclusive] <lens.zmx | -> [output.svg]
  node tools/optics.cjs mtf-svg [--stdin] [--exclusive] <lens.zmx | -> [field_idx] [output.svg]
  node tools/optics.cjs aberration-svg [--stdin] [--exclusive] <lens.zmx | -> [output.svg]
  node tools/optics.cjs ray-fan-svg [--stdin] [--exclusive] <lens.zmx | -> [field_idx] [output.svg]
  node tools/optics.cjs report [--stdin] [--exclusive] <lens.zmx | -> [output.html]
  node tools/optics.cjs rpt [--stdin] [--exclusive] <lens.zmx | -> [output.rpt]

Options:
  --stdin       Read Zemax .zmx prescription from stdin when input argument is '-'
  --out <file>  Save output to <file> (for JSON commands, also writes stdout)
  --exclusive   Publish output file atomically via sibling temp + hard link; fail if target exists
  --precision   Use precision-grade tolerances for tolerance / mc-tolerance
  --asphere     Include Conic and Even-Asphere (A4..A10) variables in optimize
  --mgf2        Use quarter-wave MgF2 AR coating for transmission
  --bbar        Use 3-layer Q-H-Q broadband AR coating (Abeles matrix) for transmission

JSON Schema:
  All JSON responses include "schema": "moonbit.optics.v1".

Input Encoding:
  Strict UTF-8 (optional UTF-8 BOM) or Zemax OpticStudio UTF-16 LE/BE with BOM.
  Empty stdin or malformed byte sequences exit 2.

Exit codes:
  0  Valid / solved and physically certified / diff passed / report written
  2  Usage, file/stdin/stdout I/O, encoding, exclusive collision, or Zemax parse/validation error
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
  if (raw.length === 0) {
    console.error(`Empty input for Zemax .zmx document in ${label}`);
    process.exit(2);
  }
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
    let raw;
    try {
      raw = fs.readFileSync(0);
    } catch (err) {
      console.error(`Failed to read stdin: ${err.message}`);
      process.exit(2);
    }
    return decodeZmxBytesStrict(raw, "stdin");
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

function writeFileOutput(destPath, content, exclusive) {
  const resolved = path.resolve(destPath);
  const parent = path.dirname(resolved);
  if (!exclusive) {
    try {
      fs.writeFileSync(resolved, content, "utf8");
      return;
    } catch (err) {
      console.error(`Failed to write '${destPath}': ${err.message}`);
      process.exit(2);
    }
  }
  // Exclusive atomic publish: sibling temp file -> fsync -> close -> hard-link -> unlink temp
  const tmpName = `.optics-tmp-${process.pid}-${crypto.randomBytes(6).toString("hex")}`;
  const tmpPath = path.join(parent, tmpName);
  let fd = null;
  let linked = false;
  try {
    fd = fs.openSync(tmpPath, "wx", 0o644);
    fs.writeFileSync(fd, content, "utf8");
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = null;
    fs.linkSync(tmpPath, resolved);
    linked = true;
  } catch (err) {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch (_) {}
    }
    try {
      if (fs.existsSync(tmpPath)) {
        fs.unlinkSync(tmpPath);
      }
    } catch (_) {}
    console.error(`Failed exclusive publish to '${destPath}': ${err.message}`);
    process.exit(2);
  }
  try {
    fs.unlinkSync(tmpPath);
  } catch (err) {
    console.error(
      `Published '${destPath}' but failed cleaning temp '${tmpPath}': ${err.message}`
    );
    process.exit(2);
  }
  if (!linked) {
    process.exit(2);
  }
}

function writeStdoutAndExit(text, exitCode) {
  process.stdout.on("error", (err) => {
    console.error(`stdout: ${err.message}`);
    process.exit(2);
  });
  process.stdout.write(text, () => {
    process.exit(exitCode);
  });
}

function parseFlags(args) {
  let allowStdin = false;
  let exclusive = false;
  let precision = false;
  let asphere = false;
  let mgf2 = false;
  let bbar = false;
  let outPath = null;
  const positional = [];
  for (let i = 0; i < args.length; i++) {
    const tok = args[i];
    if (tok === "--stdin") {
      allowStdin = true;
    } else if (tok === "--exclusive") {
      exclusive = true;
    } else if (tok === "--precision") {
      precision = true;
    } else if (tok === "--asphere") {
      asphere = true;
    } else if (tok === "--mgf2") {
      mgf2 = true;
    } else if (tok === "--bbar") {
      bbar = true;
    } else if (tok === "--out") {
      if (i + 1 >= args.length) {
        console.error("--out requires a destination file path");
        process.exit(2);
      }
      outPath = args[++i];
    } else if (tok.startsWith("--")) {
      console.error(`Unknown option '${tok}'. Use --help.`);
      process.exit(2);
    } else {
      positional.push(tok);
    }
  }
  return {
    allowStdin,
    exclusive,
    precision,
    asphere,
    mgf2,
    bbar,
    outPath,
    positional,
  };
}

function emitJson(resStr, parsed, code, outPath, exclusive) {
  if (outPath && parsed.ok) {
    writeFileOutput(outPath, resStr + "\n", exclusive);
  }
  writeStdoutAndExit(resStr + "\n", code);
}

function emitArtifact(res, expectedPrefix, dest, exclusive) {
  if (!res.startsWith(expectedPrefix)) {
    process.stderr.write(res + "\n");
    process.exit(2);
  }
  if (dest) {
    writeFileOutput(dest, res, exclusive);
    process.exit(0);
  } else {
    writeStdoutAndExit(res, 0);
  }
}

function parseFieldAndDest(positional, outPath) {
  let fidx = 0;
  let dest = outPath;
  if (positional.length >= 2) {
    if (/^-?\d+$/.test(positional[1])) {
      fidx = Number(positional[1]);
      if (!Number.isInteger(fidx) || fidx < 0) {
        console.error("field_idx must be a non-negative integer");
        process.exit(2);
      }
      if (!dest && positional.length >= 3) {
        dest = positional[2];
      }
    } else if (!dest) {
      dest = positional[1];
    }
  }
  return { fidx, dest };
}

function main() {
  const rawArgv = process.argv.slice(2);
  if (
    rawArgv.length === 0 ||
    (rawArgv.length === 1 && (rawArgv[0] === "--help" || rawArgv[0] === "-h"))
  ) {
    writeStdoutAndExit(HELP_TEXT, 0);
    return;
  }

  const cmd = rawArgv[0];
  const {
    allowStdin,
    exclusive,
    precision,
    asphere,
    mgf2,
    bbar,
    outPath,
    positional,
  } = parseFlags(rawArgv.slice(1));

  if (positional.length < 1) {
    console.error(`Missing .zmx path for command '${cmd}'. Use --help.`);
    process.exit(2);
  }

  const core = loadCore();

  if (cmd === "diff") {
    if (positional.length < 2) {
      console.error(
        "Usage: diff <baseline.zmx> <candidate.zmx> [max_efl_drift_mm] [max_rms_increase_mm] [max_strehl_drop]"
      );
      process.exit(2);
    }
    const baseText = readInputText(positional[0], false);
    const candText = readInputText(positional[1], false);
    const maxEfl = positional.length >= 3 ? Number(positional[2]) : 0.5;
    const maxRms = positional.length >= 4 ? Number(positional[3]) : 0.005;
    const maxStrehl = positional.length >= 5 ? Number(positional[4]) : 0.05;
    if (
      !Number.isFinite(maxEfl) ||
      !Number.isFinite(maxRms) ||
      !Number.isFinite(maxStrehl) ||
      maxEfl < 0 ||
      maxRms < 0 ||
      maxStrehl < 0
    ) {
      console.error(
        "max_efl_drift_mm, max_rms_increase_mm, and max_strehl_drop must be finite numbers >= 0"
      );
      process.exit(2);
    }
    const resStr = core.diff_zmx_json(
      baseText,
      candText,
      maxEfl,
      maxRms,
      maxStrehl
    );
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.diff.passed ? 0 : 3;
    emitJson(resStr, parsed, code, outPath, exclusive);
    return;
  }

  const zmxText = readInputText(positional[0], allowStdin);

  if (cmd === "validate") {
    const resStr = core.validate_zmx_json(zmxText);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "analyze") {
    const resStr = core.analyze_zmx_json(zmxText);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.snapshot.audit.certified ? 0 : 3;
    emitJson(resStr, parsed, code, outPath, exclusive);
  } else if (cmd === "lsa") {
    const resStr = core.lsa_zmx_json(zmxText);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "field-curves") {
    const resStr = core.field_curves_zmx_json(zmxText);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "ray-fan") {
    const fidx = positional.length >= 2 ? Number(positional[1]) : 0;
    if (!Number.isInteger(fidx) || fidx < 0) {
      console.error("field_idx must be a non-negative integer");
      process.exit(2);
    }
    const resStr = core.ray_fan_zmx_json(zmxText, fidx);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "encircled-energy") {
    const fidx = positional.length >= 2 ? Number(positional[1]) : 0;
    if (!Number.isInteger(fidx) || fidx < 0) {
      console.error("field_idx must be a non-negative integer");
      process.exit(2);
    }
    const resStr = core.encircled_energy_zmx_json(zmxText, fidx);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "poly-mtf") {
    const fidx = positional.length >= 2 ? Number(positional[1]) : 0;
    if (!Number.isInteger(fidx) || fidx < 0) {
      console.error("field_idx must be a non-negative integer");
      process.exit(2);
    }
    const resStr = core.poly_mtf_zmx_json(zmxText, fidx);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "gaussian") {
    if (positional.length < 2) {
      console.error("Usage: gaussian <lens.zmx> <waist_mm> [waist_z_mm] [m2]");
      process.exit(2);
    }
    const waist = Number(positional[1]);
    const waistZ = positional.length >= 3 ? Number(positional[2]) : 0.0;
    const m2 = positional.length >= 4 ? Number(positional[3]) : 1.0;
    if (
      !Number.isFinite(waist) ||
      waist <= 0 ||
      !Number.isFinite(waistZ) ||
      !Number.isFinite(m2) ||
      m2 < 1.0
    ) {
      console.error("waist_mm must be > 0, waist_z_mm finite, and m2 >= 1.0");
      process.exit(2);
    }
    const resStr = core.gaussian_zmx_json(zmxText, waist, waistZ, m2);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "transmission") {
    const resStr = bbar
      ? core.transmission_bbar_zmx_json(zmxText)
      : core.transmission_zmx_json(zmxText, mgf2);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "through-focus") {
    if (positional.length < 3) {
      console.error(
        "Usage: through-focus <lens.zmx> <freq_lpmm> <half_span_mm>"
      );
      process.exit(2);
    }
    const freq = Number(positional[1]);
    const span = Number(positional[2]);
    if (
      !Number.isFinite(freq) ||
      freq <= 0 ||
      !Number.isFinite(span) ||
      span <= 0
    ) {
      console.error(
        "freq_lpmm and half_span_mm must be positive finite numbers"
      );
      process.exit(2);
    }
    const resStr = core.through_focus_zmx_json(zmxText, freq, span);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "tolerance") {
    const resStr = core.tolerance_zmx_json(zmxText, precision);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "mc-tolerance") {
    const trials = positional.length >= 2 ? Number(positional[1]) : 40;
    const seed = positional.length >= 3 ? Number(positional[2]) : 20261130;
    const specLimit = positional.length >= 4 ? Number(positional[3]) : 0.0;
    if (!Number.isInteger(trials) || trials < 5) {
      console.error("trials must be an integer >= 5");
      process.exit(2);
    }
    if (!Number.isInteger(seed) || seed < 0) {
      console.error("seed must be a non-negative integer");
      process.exit(2);
    }
    if (!Number.isFinite(specLimit) || specLimit < 0) {
      console.error("spec_limit_rms_mm must be a finite number >= 0");
      process.exit(2);
    }
    const resStr =
      positional.length >= 3
        ? core.mc_tolerance_seeded_zmx_json(
            zmxText,
            precision,
            trials,
            seed,
            specLimit
          )
        : core.mc_tolerance_zmx_json(zmxText, precision, trials);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "optimize") {
    const targetEfl = positional.length >= 2 ? Number(positional[1]) : 0.0;
    if (!Number.isFinite(targetEfl)) {
      console.error("target_efl_mm must be a finite number");
      process.exit(2);
    }
    const resStr = asphere
      ? core.optimize_asphere_zmx_json(zmxText, targetEfl)
      : core.optimize_zmx_json(zmxText, targetEfl);
    const parsed = JSON.parse(resStr);
    emitJson(resStr, parsed, parsed.ok ? 0 : 2, outPath, exclusive);
  } else if (cmd === "layout") {
    const dest = outPath || (positional.length >= 2 ? positional[1] : null);
    emitArtifact(core.render_layout_svg_from_zmx(zmxText), "<svg", dest, exclusive);
  } else if (cmd === "spot") {
    const dest = outPath || (positional.length >= 2 ? positional[1] : null);
    emitArtifact(core.render_spot_svg_from_zmx(zmxText), "<svg", dest, exclusive);
  } else if (cmd === "mtf-svg") {
    const { fidx, dest } = parseFieldAndDest(positional, outPath);
    emitArtifact(
      core.render_mtf_svg_from_zmx(zmxText, fidx),
      "<svg",
      dest,
      exclusive
    );
  } else if (cmd === "aberration-svg") {
    const dest = outPath || (positional.length >= 2 ? positional[1] : null);
    emitArtifact(
      core.render_aberration_svg_from_zmx(zmxText),
      "<svg",
      dest,
      exclusive
    );
  } else if (cmd === "ray-fan-svg") {
    const { fidx, dest } = parseFieldAndDest(positional, outPath);
    emitArtifact(
      core.render_ray_fan_svg_from_zmx(zmxText, fidx),
      "<svg",
      dest,
      exclusive
    );
  } else if (cmd === "report") {
    const dest = outPath || (positional.length >= 2 ? positional[1] : null);
    emitArtifact(
      core.render_report_html_from_zmx(zmxText),
      "<!DOCTYPE html>",
      dest,
      exclusive
    );
  } else if (cmd === "rpt") {
    const res = core.format_report_text_from_zmx(zmxText);
    if (res.startsWith('{"ok":false')) {
      process.stderr.write(res + "\n");
      process.exit(2);
    }
    const dest = outPath || (positional.length >= 2 ? positional[1] : null);
    if (dest) {
      writeFileOutput(dest, res, exclusive);
      process.exit(0);
    } else {
      writeStdoutAndExit(res, 0);
    }
  } else {
    console.error(`Unknown command '${cmd}'. Use --help.`);
    process.exit(2);
  }
}

main();
