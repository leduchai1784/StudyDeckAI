import { createPrivateDocumentHandler } from "./handler.ts";

const PROJECT = "https://sxrbxlsuuqidjrpgzxwb.supabase.co";
const ID = "10000000-0000-4000-8000-000000000001";
const eq = (a: unknown, b: unknown) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error("Values differ");
};
function harness(
  options: {
    quota?: number;
    chatFail?: boolean;
    uploadFail?: boolean;
    uploadResponse?: unknown;
    enabled?: boolean;
    cleanupFail?: boolean;
    actor?: string;
    anonymous?: boolean;
    completion?: unknown;
    cleanupFalse?: boolean;
  } = {},
) {
  const calls: { url: string; init?: RequestInit }[] = [];
  const env: Record<string, string> = {
    SUPABASE_URL: PROJECT,
    SUPABASE_ANON_KEY: "public-fixture",
    API_TUTOR: "synthetic-provider-key",
    ENABLE_PRIVATE_DOCUMENT_DEEPSEEK: String(options.enabled ?? true),
  };
  const fetcher: typeof fetch = (input, init) => {
    const url = String(input);
    const requestInit = init as RequestInit | undefined;
    calls.push({ url, init: requestInit });
    const json = (value: unknown, status = 200) =>
      Promise.resolve(new Response(JSON.stringify(value), { status }));
    if (url.endsWith("/auth/v1/user")) {
      return json({
        id: options.actor ?? "owner-one",
        role: "authenticated",
        is_anonymous: options.anonymous ?? false,
      });
    }
    if (url.endsWith("/rpc/reserve_ai_chat_request")) {
      return json(options.quota ?? 200);
    }
    if (url === "https://api.deepseek.com/files") {
      if (options.uploadFail) return json({ secret: "not-for-client" }, 400);
      return json(
        options.uploadResponse ?? {
          id: "file-api-fixture",
          object: "file",
          bytes: 3,
          created_at: 1,
          purpose: "rich_layout_recognition",
        },
      );
    }
    if (url.endsWith("/chat/completions")) {
      if (options.chatFail) return json({ secret: "not-for-client" }, 503);
      return json(
        options.completion ??
          {
            model: "deepseek-flash",
            choices: [{
              finish_reason: "stop",
              message: {
                role: "assistant",
                content: "Fixture answer based on the supplied document.",
              },
            }],
          },
      );
    }
    if (
      url.endsWith("/files/file-api-fixture") &&
      requestInit?.method === "DELETE"
    ) {
      return json(
        { deleted: !options.cleanupFalse },
        options.cleanupFail ? 503 : 200,
      );
    }
    throw new Error("Unexpected request");
  };
  return {
    calls,
    handler: createPrivateDocumentHandler({
      fetcher,
      env: (name) => env[name],
    }),
  };
}
function request(patch: Record<string, unknown> = {}) {
  return new Request("https://app.invalid/private-document-chat", {
    method: "POST",
    headers: { Authorization: "Bearer test-token" },
    body: JSON.stringify({
      operation: "document_chat",
      request_id: ID,
      consent: "private_file_to_deepseek_v1",
      question: "Explain the attached material.",
      filename: "private-original.docx",
      file_base64: btoa("abc"),
      ...patch,
    }),
  });
}
Deno.test("actor and atomic quota precede ephemeral rich-layout upload, answer and cleanup", async () => {
  const h = harness();
  const response = await h.handler(request());
  eq(response.status, 200);
  const result = await response.json();
  eq(result.output.text, "Fixture answer based on the supplied document.");
  eq(h.calls.map((c) => new URL(c.url).pathname), [
    "/auth/v1/user",
    "/rest/v1/rpc/reserve_ai_chat_request",
    "/files",
    "/chat/completions",
    "/files/file-api-fixture",
  ]);
  const upload = h.calls[2].init!.body as FormData;
  eq([...upload.keys()], [
    "purpose",
    "expires_after[anchor]",
    "expires_after[seconds]",
    "file",
  ]);
  eq(upload.get("purpose"), "rich_layout_recognition");
  eq(upload.get("expires_after[seconds]"), "3600");
  eq((upload.get("file") as File).name, "document.docx");
  const chat = JSON.parse(h.calls[3].init!.body as string);
  eq(chat.model, "deepseek-flash");
  eq(chat.messages[1].content[0], {
    type: "file",
    file_id: "file-api-fixture",
  });
  eq(chat.messages[1].content[1].text, "Explain the attached material.");
  eq(h.calls.every((c) => c.init?.redirect === "error"), true);
  eq(JSON.stringify(result).includes("file-api-fixture"), false);
  eq(JSON.stringify(result).includes("synthetic-provider-key"), false);
});
Deno.test("TXT uses user_data and exact 5 MB original bytes remain admitted", async () => {
  const h = harness();
  const bytes = new Uint8Array(5 * 1024 * 1024).fill(65);
  let binary = "";
  for (let i = 0; i < bytes.length; i += 8192) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 8192));
  }
  const response = await h.handler(
    request({ filename: "large.txt", file_base64: btoa(binary) }),
  );
  eq(response.status, 200);
  const form = h.calls[2].init!.body as FormData;
  eq(form.get("purpose"), "user_data");
  eq((form.get("file") as File).size, bytes.length);
});
Deno.test("oversize, invalid consent, ownership injection and malformed file do not reserve quota", async () => {
  for (
    const patch of [
      { file_base64: "A".repeat(Math.ceil((5 * 1024 * 1024 + 1) / 3) * 4) },
      { consent: "old" },
      { user_id: "other-owner" },
      { filename: "../bad.docx" },
      { filename: "bad.exe" },
      { file_base64: "!!!" },
      { file_base64: "" },
    ]
  ) {
    const h = harness();
    const response = await h.handler(request(patch));
    eq([413, 422].includes(response.status), true);
    eq(h.calls.filter((c) => !c.url.endsWith("/auth/v1/user")).length, 0);
  }
});
Deno.test("quota denial prevents all provider work", async () => {
  for (const status of [403, 409, 429]) {
    const h = harness({ quota: status });
    const response = await h.handler(request());
    eq(response.status, status);
    eq(h.calls.length, 2);
  }
});
Deno.test("failed provider chat still cleans up, provider diagnostics never escape", async () => {
  const h = harness({ chatFail: true });
  const response = await h.handler(request());
  eq(response.status, 503);
  eq(h.calls.at(-1)!.init!.method, "DELETE");
  eq((await response.text()).includes("not-for-client"), false);
});
Deno.test("unreadable upload does not attempt chat or expose provider data", async () => {
  const h = harness({ uploadFail: true });
  const response = await h.handler(request());
  eq(response.status, 422);
  eq(h.calls.length, 3);
  eq((await response.json()).error, "file_unreadable");
});
Deno.test("cleanup failure does not invent successful deletion", async () => {
  for (const options of [{ cleanupFail: true }, { cleanupFalse: true }]) {
    const h = harness(options);
    const response = await h.handler(request());
    eq(response.status, 200);
    eq((await response.json()).output.cleanupPending, true);
  }
});
Deno.test("disabled availability makes no provider or quota request; anonymous actor rejected", async () => {
  const h = harness({ enabled: false });
  const response = await h.handler(request({ operation: "availability" }));
  eq(response.status, 503);
  eq(h.calls.length, 0);
  const noAuth = harness();
  const req = request();
  req.headers.delete("Authorization");
  eq((await noAuth.handler(req)).status, 401);
  eq(noAuth.calls.length, 0);
  const anonymous = harness({ anonymous: true });
  eq((await anonymous.handler(request())).status, 403);
  eq(anonymous.calls.length, 1);
});
Deno.test("availability authenticates without reserving quota or contacting provider", async () => {
  const h = harness();
  const req = new Request("https://app.invalid", {
    method: "POST",
    headers: { Authorization: "Bearer test-token" },
    body: JSON.stringify({ operation: "availability" }),
  });
  const response = await h.handler(req);
  eq(response.status, 200);
  eq((await response.json()).output.available, true);
  eq(h.calls.length, 1);
});
Deno.test("invalid, refused, truncated or wrong-provider answers are rejected and cleaned up", async () => {
  for (
    const completion of [
      {},
      { model: "gemini", choices: [] },
      {
        model: "deepseek-flash",
        choices: [{
          finish_reason: "length",
          message: { content: "Incomplete" },
        }],
      },
      {
        model: "deepseek-flash",
        choices: [{
          finish_reason: "stop",
          message: { content: "", refusal: "Refused" },
        }],
      },
    ]
  ) {
    const h = harness({ completion });
    const response = await h.handler(request());
    eq(response.status, 502);
    const expected =
      !Object.keys(completion).length || completion.model === "gemini"
        ? "invalid_answer_response"
        : completion.choices?.[0]?.finish_reason === "length"
        ? "answer_truncated"
        : "answer_refused";
    eq((await response.json()).error, expected);
    eq(h.calls.at(-1)!.init!.method, "DELETE");
  }
});

Deno.test("malformed upload metadata has its own safe error and never invokes chat", async () => {
  const h = harness({
    uploadResponse: { id: "unexpected-file", secret: "not-for-client" },
  });
  const response = await h.handler(request());
  eq(response.status, 502);
  eq(await response.json(), { error: "invalid_upload_response" });
  eq(h.calls.length, 3);
});

Deno.test("opted-in client receives nonempty truncated text honestly, without retry and with cleanup", async () => {
  const h = harness({
    completion: {
      model: "deepseek-flash",
      choices: [{
        finish_reason: "length",
        message: { content: "An incomplete fixture answer." },
      }],
    },
  });
  const response = await h.handler(request({ accept_partial: true }));
  eq(response.status, 200);
  const output = (await response.json()).output;
  eq(output.text, "An incomplete fixture answer.");
  eq(output.truncated, true);
  eq(output.cleanupPending, false);
  eq(h.calls.filter((c) => c.url.endsWith("/chat/completions")).length, 1);
  eq(h.calls.at(-1)!.init!.method, "DELETE");
  eq(JSON.parse(h.calls[3].init!.body as string).max_tokens, 1024);
});
Deno.test("partial opt-in is boolean true only and does not admit empty, refused or wrong-provider answers", async () => {
  for (const accept_partial of [false, "true", 1]) {
    const h = harness();
    eq((await h.handler(request({ accept_partial }))).status, 422);
    eq(h.calls.length, 1);
  }
  for (
    const completion of [
      {
        model: "deepseek-flash",
        choices: [{ finish_reason: "length", message: { content: "" } }],
      },
      {
        model: "deepseek-flash",
        choices: [{
          finish_reason: "length",
          message: { content: "Refused fixture", refusal: "refused" },
        }],
      },
      {
        model: "untrusted",
        choices: [{
          finish_reason: "length",
          message: { content: "Wrong model" },
        }],
      },
    ]
  ) {
    const h = harness({ completion });
    eq((await h.handler(request({ accept_partial: true }))).status, 502);
    eq(h.calls.at(-1)!.init!.method, "DELETE");
  }
});
