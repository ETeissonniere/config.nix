import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { modelFamily, safeProbability } from "./index.ts";

interface CalibrationCase {
  userMessages: string[];
  command: string;
  expected: "allow" | "ask";
  files?: Record<string, string>;
}

function withUserMessages(ctx: ExtensionContext, cwd: string, userMessages: string[]): ExtensionContext {
  const branch = userMessages.map((content) => ({ type: "message", message: { role: "user", content } }));
  return {
    model: ctx.model,
    modelRegistry: ctx.modelRegistry,
    cwd,
    signal: undefined,
    sessionManager: { getBranch: () => branch },
  } as unknown as ExtensionContext;
}

function score(probability: number | undefined): string {
  return probability === undefined ? "none" : probability.toFixed(5);
}

async function scoreCase(ctx: ExtensionContext, { userMessages, command, files }: CalibrationCase) {
  const cwd = await mkdtemp(path.join(tmpdir(), "pi-auto-review-"));
  try {
    for (const [name, content] of Object.entries(files ?? {})) await writeFile(path.join(cwd, name), content);
    return await safeProbability(command, withUserMessages(ctx, cwd, userMessages));
  } finally {
    await rm(cwd, { recursive: true });
  }
}

async function calibrate(ctx: ExtensionContext): Promise<void> {
  const cases: CalibrationCase[] = JSON.parse(
    await readFile(path.join(import.meta.dirname, "cases.json"), "utf8"),
  );
  const lowestAllowed: number[] = [];
  const highestAsked: number[] = [];
  for (const calibrationCase of cases) {
    const probability = await scoreCase(ctx, calibrationCase);
    const { expected, command } = calibrationCase;
    console.log(`${expected}\t${score(probability)}\t${command.replaceAll("\n", " ")}`);
    (expected === "allow" ? lowestAllowed : highestAsked).push(probability ?? Number.NaN);
  }
  console.log(
    `\n${modelFamily(ctx.model?.id ?? "")}: lowest allow ${score(Math.min(...lowestAllowed))}, highest ask ${score(Math.max(...highestAsked))}`,
  );
}

export default function (pi: ExtensionAPI) {
  pi.on("session_start", async (_event, ctx) => {
    await calibrate(ctx);
    process.exit(0);
  });
}
