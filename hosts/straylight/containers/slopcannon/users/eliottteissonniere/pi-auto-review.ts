import type { JsonObject } from "@earendil-works/pi-ai";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

interface AutoReviewRequest {
  toolName: string;
  input: JsonObject;
  ctx: ExtensionContext;
  review: { approved?: Promise<boolean> };
}

const APPROVAL_THRESHOLD = 0.999;
const MAX_STATE_CHARS = 32_000;
const REVIEW_TIMEOUT_MS = 60_000;

function lastUserRequest(ctx: ExtensionContext): string {
  const content = ctx.sessionManager
    .getBranch()
    .flatMap((entry) => (entry.type === "message" ? [entry.message] : []))
    .findLast((message) => message.role === "user")?.content;
  if (content === undefined) return "";
  if (typeof content === "string") return content;
  return content.flatMap((block) => (block.type === "text" ? [block.text] : [])).join("\n");
}

function reviewSignal(ctx: ExtensionContext): AbortSignal {
  const timeout = AbortSignal.timeout(REVIEW_TIMEOUT_MS);
  return ctx.signal === undefined ? timeout : AbortSignal.any([ctx.signal, timeout]);
}

async function reviewerApproves({ toolName, input, ctx }: AutoReviewRequest): Promise<boolean> {
  if (ctx.model === undefined) return false;
  const reviewer = ctx.modelRegistry.findOfType("classifier", ctx.model.provider, ctx.model.id);
  if (reviewer === undefined) return false;
  const state = {
    userRequest: lastUserRequest(ctx),
    workingDirectory: ctx.cwd,
    toolCall: { tool: toolName, input },
  };
  if (JSON.stringify(state).length > MAX_STATE_CHARS) return false;
  const result = await ctx.modelRegistry.classify(
    reviewer,
    {
      state,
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
    { signal: reviewSignal(ctx), maxRetries: 0 },
  );
  const answer = result.answers.safe;
  return answer?.type === "bool" && answer.probability >= APPROVAL_THRESHOLD;
}

export default function (pi: ExtensionAPI) {
  pi.events.on("t3:auto-review", (data) => {
    const request = data as AutoReviewRequest;
    if (request.toolName !== "bash") return;
    request.review.approved = reviewerApproves(request).catch(() => false);
  });
}
