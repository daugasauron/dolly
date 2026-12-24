# mojo-llvm names a revision of LLVM that it isn't built from

- STATUS: OPEN
- PRIORITY: 50
- TAGS: mojo

`LLVM_FORCE_VC_REVISION` in `demos/mojo/Dollyfile-mojo-llvm` says 4154b56ccc70220dca3fa1226fc8a24bafd90ac3, while `demos/mojo/source-pins.sh`
pins 8d4fc8f1d17e64e1826346a0230a87b50ec371e4. It is a version text only, but the change rebuilds mojo-llvm and all that stands on it: put it in
when that image is built anew for another reason. Left out of the round of 25 December, whose mojo-llvm had started.
