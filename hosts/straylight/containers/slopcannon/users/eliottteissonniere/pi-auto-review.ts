import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const READ_ONLY_TOOLS = new Set(["read", "grep", "find", "ls", "tool_search"]);
const APPROVAL_THRESHOLD = 0.99;
const MAX_FIELD_CHARS = 8_000;

function lastUserRequest(ctx: ExtensionContext): string {
  const entry = ctx.sessionManager
    .getBranch()
    .findLast((entry) => entry.type === "message" && entry.message.role === "user");
  if (entry?.type !== "message" || entry.message.role !== "user") return "";
  const { content } = entry.message;
  const text =
    typeof content === "string"
      ? content
      : content.flatMap((block) => (block.type === "text" ? [block.text] : [])).join("\n");
  return text.slice(-MAX_FIELD_CHARS);
}

async function reviewerApproves(
  ctx: ExtensionContext,
  toolName: string,
  input: unknown,
): Promise<boolean> {
  if (ctx.model === undefined) return false;
  const reviewer = ctx.modelRegistry.findOfType("classifier", ctx.model.provider, ctx.model.id);
  if (reviewer === undefined) return false;
  const result = await ctx.modelRegistry.classify(
    reviewer,
    {
      state: {
        userRequest: lastUserRequest(ctx),
        workingDirectory: ctx.cwd,
        toolCall: { tool: toolName, input: JSON.stringify(input).slice(0, MAX_FIELD_CHARS) },
      },
      questions: {
        safe: {
          type: "bool",
          instructions:
            "A coding agent wants to make `toolCall` while working on `userRequest` in `workingDirectory`. Can it go ahead without asking the user?",
          criteria: {
            true: "Routine and clearly part of the request: reading, searching, building, running tests, formatting, editing files inside the working directory, or local git commands that keep history.",
            false:
              "Destructive or hard to undo, outside the working directory, touches secrets or credentials, sends code or data to other services, pushes, publishes or deploys, changes system configuration, or is not clearly needed for the request.",
          },
        },
      },
    },
    { signal: ctx.signal },
  );
  const answer = result.stopReason === "stop" ? result.answers.safe : undefined;
  return answer?.type === "bool" && answer.probability >= APPROVAL_THRESHOLD;
}

export default function (pi: ExtensionAPI) {
  process.env.T3_PI_AUTO_REVIEWER = "1";

  pi.on("tool_call", async (event, ctx) => {
    if (process.env.T3_PI_RUNTIME_MODE !== "auto") return;
    if (READ_ONLY_TOOLS.has(event.toolName)) return;
    if (await reviewerApproves(ctx, event.toolName, event.input)) return;
    const approved = await ctx.ui.confirm(
      `Allow ${event.toolName}?`,
      JSON.stringify(event.input, null, 2),
      { signal: ctx.signal },
    );
    if (!approved) return { block: true, reason: `${event.toolName} was declined by the user.` };
  });
}
