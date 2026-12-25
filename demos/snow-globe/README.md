# Snow globe

A village in water behind glass, on a table with a candle. Shake it and the storm follows the hand; the snow sinks and
lies on the roofs. A tap on the glass lifts it, the wooden foot winds a music box, and a word or a figure drawn in one go
stands in the snow in gold.

- `snow-globe-build`: the program.

`snow-globe` draws on the graphics card (`gpu@0`) and needs one: without WebGPU it says so. `globe.hpp` has the shaders and
says what each does. Outside Dolly the program reads a script and writes its card calls to the file `TAPE` names.
