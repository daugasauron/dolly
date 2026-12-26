// In the runtime's Worker, before it runs: says how many bytes of packs have come. The page cannot see a Worker's downloads.
const channel = new BroadcastChannel("bell-bytes"), whole = globalThis.fetch;
globalThis.fetch = async (target, init) => {
  const answer = await whole(target, init);
  if (!answer.body || !String(target?.url ?? target).includes(".snapshot.gz")) return answer;
  const counted = new TransformStream({ transform(bytes, out) { channel.postMessage(bytes.length); out.enqueue(bytes); } });
  return new Response(answer.body.pipeThrough(counted), { status: answer.status, headers: answer.headers });
};
