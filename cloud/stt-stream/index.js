"use strict";

const {createGateway} = require("./server");
const {createRuntime} = require("./runtime");

async function main() {
  const runtime = createRuntime();
  const gateway = createGateway(runtime);
  const port = Number(process.env.PORT || 8080);
  gateway.server.listen(port, "0.0.0.0");
  let shuttingDown = false;
  async function shutdown() {
    if (shuttingDown) return;
    shuttingDown = true;
    await gateway.close();
    await runtime.close();
  }
  process.once("SIGTERM", shutdown);
  process.once("SIGINT", shutdown);
}

main().catch(() => {
  console.error("Streaming service could not start; verify runtime configuration.");
  process.exitCode = 1;
});
