// What things.wgsl takes from its own language, for the processors.
#pragma once
#include <math.h>
#include <stdint.h>
namespace drawn {
using f32 = float; using i32 = int32_t; using u32 = uint32_t;
struct vec2f { f32 x, y; vec2f(f32 a, f32 b) : x(a), y(b) {} };
struct vec3f { f32 x = 0, y = 0, z = 0; vec3f() {} vec3f(f32 a, f32 b, f32 c) : x(a), y(b), z(c) {} };
struct vec4f { f32 x = 0, y = 0, z = 0, w = 0; vec4f() {} vec4f(f32 a, f32 b, f32 c, f32 d) : x(a), y(b), z(c), w(d) {} vec4f(vec3f a, f32 d) : x(a.x), y(a.y), z(a.z), w(d) {} };
inline vec3f operator+(vec3f a, vec3f b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
inline vec3f operator-(vec3f a, vec3f b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
inline vec3f operator*(vec3f a, vec3f b) { return {a.x * b.x, a.y * b.y, a.z * b.z}; }
inline vec3f operator*(vec3f a, f32 k) { return {a.x * k, a.y * k, a.z * k}; }
inline vec3f &operator+=(vec3f &a, vec3f b) { return a = a + b; }
inline vec3f rgb(vec4f a) { return {a.x, a.y, a.z}; }
template <class T> inline T select(T no, T yes, bool which) { return which ? yes : no; }
inline f32 select(double no, double yes, bool which) { return (f32)(which ? yes : no); }
inline f32 min(f32 a, f32 b) { return a < b ? a : b; }
inline f32 max(f32 a, f32 b) { return a > b ? a : b; }
inline f32 clamp(f32 v, f32 low, f32 high) { return min(max(v, low), high); }
inline f32 abs(f32 v) { return fabsf(v); }
inline f32 floor(f32 v) { return floorf(v); }
inline f32 sqrt(f32 v) { return sqrtf(v); }
inline f32 pow(f32 a, f32 b) { return powf(a, b); }
inline f32 exp(f32 v) { return expf(v); }
inline f32 log(f32 v) { return logf(v); }
inline f32 sin(f32 v) { return sinf(v); }
inline f32 cos(f32 v) { return cosf(v); }
inline f32 atan2(f32 a, f32 b) { return atan2f(a, b); }
inline f32 length(vec2f a) { return sqrtf(a.x * a.x + a.y * a.y); }
static thread_local vec3f DAY, WARM; static thread_local f32 ABOUT;
#include "drawn.inc"
}
