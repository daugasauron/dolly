# things.wgsl as C++, for where there is no graphics card: only how things are declared differs
/^struct /,/^}/{
s/([A-Za-z]+): array<([a-z0-9]+), ([0-9]+)>,/\2 \1[\3];/g
s/([A-Za-z]+): ([a-z0-9]+),/\2 \1;/g
s/^}$/};/
}
/^};$/a\
static Scene S;
s/^const ([A-Z]+) =/static const f32 \1 =/
s/([A-Za-z]+): (f32|i32|vec3f|vec4f|bool)([,)])/\2 \1\3/g
s/^fn ([a-z]+)\((.*)\) -> ([a-z0-9]+) \{/static inline \3 \1(\2) {/
s/(^|[ ;{(])let /\1const auto /g
s/(^|[ ;{(])var /\1auto /g
