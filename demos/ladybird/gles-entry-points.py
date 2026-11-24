#!/usr/bin/env python3
"""Usage: gles-entry-points.py GLFunctions.json OUTPUT.cpp

Writes the GL ES functions LibWeb's WebGL calls (its GLFunctions.json), each a call through
eglGetProcAddress. Dolly's Mesa exports EGL alone, and no Mesa library has the 33 of them that are
ANGLE's own (the *RobustANGLE functions among them): such a call stops the program, named. WebGL is
off on Dolly (LibWeb's OpenGLContext makes no context there), so none is called."""
import json
import sys

functions = json.load(open(sys.argv[1]))
with open(sys.argv[2], "w") as out:
    out.write("""#define GL_GLEXT_PROTOTYPES 1
#include <EGL/egl.h>
#include <GLES2/gl2.h>
#include <GLES2/gl2ext.h>
extern "C" {
#include <GLES2/gl2ext_angle.h>
}
#include <GLES3/gl3.h>
#include <stdio.h>
#include <stdlib.h>

template<typename Entry>
static Entry entry_point(char const* name)
{
    auto* entry = reinterpret_cast<Entry>(eglGetProcAddress(name));
    if (!entry) {
        fprintf(stderr, "%s: Dolly's EGL has no such GL ES function\\n", name);
        abort();
    }
    return entry;
}
""")
    for function in functions:
        name = function["name"]
        parameters = ", ".join(f"{arg['type']} {arg['name']}" for arg in function["args"])
        arguments = ", ".join(arg["name"] for arg in function["args"])
        out.write(f"""
extern "C" {function['return']} GL_APIENTRY {name}({parameters})
{{
    static auto entry = entry_point<decltype(&{name})>("{name}");
    return entry({arguments});
}}
""")
