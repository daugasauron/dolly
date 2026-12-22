# landing follow-ups after the first release

- STATUS: OPEN
- PRIORITY: 100
- TAGS: landing

Left by the landing's stream A (final report, 22 December 02:00, feature/landing 99e70de06):
- Godot games have no way back to home.
- An X tile's window is titled "Xsdl"; Donna's X window has no name or class and cannot be sized.
- GridCraft as an X client in cher never mapped its window, so the Craft apps stay page programs.
- Ladybird's tile installs whitney-fonts (66 MiB in place of 47) until ladybird-whitney carries its
  Nerd Font (the morning round's rebuild).
The key bar's re-layout under the first touch is its own task (key-bar-relayout).
- amy-gui (demos/desktop/amy-gui/amy-gui.zig:442) shows a remove button for the packages an image
  holds; amy refuses it. Show none.
- On a phone without WebGPU, the page's "No GPU" note covers the last row of cher's panel tiles and
  takes their touches (found by the cher tests, 22 December). Fixed for the next round on fix/gpu-note
  (d7de11d3f): the note fades after ten seconds and returns when a program finds no GPU. Its link
  comes first since a2ee76e5e, so a click on a program's buttons in the corner goes through the text. Its test
  passed 10 of 10 in Chrome and in Firefox (22 December, load 22 to 40).
