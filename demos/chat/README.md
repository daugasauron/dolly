# Models in this tab

- `chat`: the page's image: `dolly-llama`, curl and amy, and no model.

A page (`/chat/`) to try language models that run on the visitor's own graphics card, and to put one question to several of
them. Behind it Dolly runs [local-llm](../local-llm/README.md)'s `dolly-llama`, llama.cpp on WebGPU, unchanged; `public/main.mjs`
starts it through `console@0`, writes requests to its input and shows the events it answers with.

- **The models** are the descriptions in `../local-llm/models`, whose sizes, memory and check sums the page shows and uses, and
  one more here, Qwen3.5-0.8B, which is too weak for Pi's `/local` but fits a phone. A phone is offered those that need at most
  2.5 GB. A model is on the page when `public/models.json` has a row for it, with its maker and one line on what it is good at:
  a row is for a model that has been run on the llama.cpp this Dolly has.
- **A file is fetched only when its button is pressed.** Qwen3.5-2B and LFM3-1.7B are packages of this site (`amy install`), the
  others come from Hugging Face (`../local-llm/fetch.slop`: a break is continued, the SHA-256 is checked). They stay in the tab
  until it is closed, or one has to go for another: they lie in its memory.
- **One model is on the card at a time.** Another one takes its place and reads the whole talk. Before a file is fetched the page
  asks the card for the room the model needs, at most 6 GB, as WebGPU does not say how much memory a card has.
- The speed is the engine's own measurement of the tokens it wrote.

`npm run image -- chat`, then `DOLLY_PORT=9608 node demos/chat/serve.mjs`.
