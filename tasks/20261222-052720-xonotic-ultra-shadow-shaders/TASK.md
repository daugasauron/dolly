# Xonotic at ultra: weapon lights ask for shadow shaders that have no WGSL

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: xonotic,gpu,0.1.12

Found by the games test agent (22 December): at the ultra and ultimate presets a weapon's light asks
for shadow shaders with no WGSL; Drawn() in demos/xonotic's dpgpurast.c then also drops the reflection
cube from the frame. One of three GPU runs showed it, so the test keeps bots at the default preset.
Done when those shaders exist, or such a light is drawn without its shadow and nothing else is lost,
and xonotic-browser plays with bots at ultimate again, 10 times.

Closed, 27 December 2026. Not done: Xonotic plays at the settings it starts with; ultra is the player's choice.
