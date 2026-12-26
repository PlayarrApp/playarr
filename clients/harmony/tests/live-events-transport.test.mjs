import assert from "node:assert/strict";
import test from "node:test";
import { loadEts, settle } from "./ets-loader.mjs";

let client = null;
class FakeClient {
  listeners = new Map();
  result = new Promise((resolve) => {
    this.answer = resolve;
  });
  on(name, listener) { this.listeners.set(name, listener); }
  off(name) { this.listeners.delete(name); }
  destroy() {}
  requestInStream() { return this.result; }
  emit(name, value) { this.listeners.get(name)?.(value); }
}
const { openStreamingGetRequest } = await loadEts("net/HttpTransport.ets", {
  stubs: {
    http: {
      createHttp: () => (client = new FakeClient()),
      RequestMethod: { GET: "GET" },
      HttpDataType: { ARRAY_BUFFER: 2 },
    },
  },
});

function open() {
  const calls = [];
  openStreamingGetRequest("https://example.com/events", new Map(), 1000, {
    onHeaders: (status, type) => calls.push(["headers", status, type]),
    onChunk: () => calls.push(["chunk"]),
    onEnd: (clean) => calls.push(["end", clean]),
  });
  return calls;
}

test("an event stream is reported as soon as its headers arrive", async () => {
  const calls = open();
  client.emit("headersReceive", { "content-type": "text/event-stream" });
  client.emit("dataReceive", new ArrayBuffer(1));
  assert.deepEqual(calls, [["headers", 200, "text/event-stream"], ["chunk"]]);
  client.emit("dataEnd");
  client.answer(200);
  await settle();
  assert.deepEqual(calls.slice(2), [["end", true]]);
});

test("an error page keeps its real status, also when its body ends first", async () => {
  const calls = open();
  client.emit("headersReceive", { "content-type": "text/html" });
  client.emit("dataEnd");
  assert.deepEqual(calls, []);
  client.answer(502);
  await settle();
  assert.deepEqual(calls, [["headers", 502, "text/html"], ["end", false]]);
});
