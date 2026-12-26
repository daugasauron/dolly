// Stands in for Hugging Face: a redirect to another host, which gives FILE and breaks off after BREAK bytes the first time.
import { createReadStream } from "node:fs";
import { stat } from "node:fs/promises";
import { createServer } from "node:http";

const cors = { "access-control-allow-origin": "*", "access-control-expose-headers": "*" };
export async function publisher(file, breakAt) {
  const { size } = await stat(file), starts = []; // where each answer began
  const server = createServer((request, response) => {
    if (request.url === "/gone") return response.writeHead(404, cors).end();
    if (request.url === "/other") return response.writeHead(200, cors).end("another file");
    if (request.url === "/model") return response.writeHead(302, { ...cors, location: `http://localhost:${server.address().port}/cdn` }).end();
    const start = Number(request.headers.range?.match(/^bytes=(\d+)-$/)?.[1] ?? 0), breaks = starts.push(start) === 1;
    response.writeHead(start ? 206 : 200, { ...cors, "content-length": size - start, ...start && { "content-range": `bytes ${start}-${size - 1}/${size}` } });
    const bytes = createReadStream(file, { start, ...breaks && { end: breakAt - 1 } });
    if (breaks) bytes.pipe(response, { end: false }), bytes.on("end", () => setTimeout(() => response.destroy(), 500));
    else bytes.pipe(response);
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  return { server, starts, size, origin: `http://127.0.0.1:${server.address().port}` };
}
