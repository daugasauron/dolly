(module
  ;; Experimental, additive process operation. The base process call/layout is
  ;; unchanged; an older kernel returns ENOSYS. No image needs a new libc.
  (import "env" "memory" (memory i64 1024 262144 shared))
  (import "env" "dolly_gpu_dispatch" (func (param i64 i64) (result i32)))
  (func (export "dolly_gpu_mailbox_address") (result i64) i64.const 0)

  (global (export "DOLLY_GPU_VERSION") i32 (i32.const 0))
  (global (export "DOLLY_GPU_PROCESS_OP") i32 (i32.const 128))
  (global (export "DOLLY_GPU_SLOTS") i32 (i32.const 56))
  (global (export "DOLLY_GPU_REPLY_BYTES") i32 (i32.const 262144))
  (global (export "DOLLY_GPU_PACKET_BYTES") i32 (i32.const 1048576))
  (global (export "DOLLY_GPU_HEADER_BYTES") i32 (i32.const 32))
  (global (export "DOLLY_GPU_OPEN") i32 (i32.const 1))
  (global (export "DOLLY_GPU_OPEN_OFFSCREEN") i32 (i32.const 1))
  (global (export "DOLLY_GPU_BATCH") i32 (i32.const 2))
  (global (export "DOLLY_GPU_WAIT") i32 (i32.const 3))
  (global (export "DOLLY_GPU_READ") i32 (i32.const 4))
  (global (export "DOLLY_GPU_CLOSE") i32 (i32.const 5))
  (global (export "DOLLY_GPU_INFO") i32 (i32.const 6))
  (global (export "DOLLY_GPU_CAPABILITIES") i32 (i32.const 7))
  (global (export "DOLLY_GPU_SHOW") i32 (i32.const 9))
  (global (export "DOLLY_GPU_SHOW_NEWEST") i32 (i32.const 2))
  (global (export "DOLLY_GPU_MAX_BINDINGS") i32 (i32.const 16))
  (global (export "DOLLY_GPU_MAX_COMMANDS") i32 (i32.const 1024))
  (global (export "DOLLY_GPU_FEATURE_LARGE_BATCH") i32 (i32.const 128))
  (global (export "DOLLY_GPU_CREATE_BUFFER") i32 (i32.const 1))
  (global (export "DOLLY_GPU_WRITE_BUFFER") i32 (i32.const 2))
  (global (export "DOLLY_GPU_CREATE_SHADER") i32 (i32.const 3))
  (global (export "DOLLY_GPU_RENDER_PIPELINE") i32 (i32.const 4))
  (global (export "DOLLY_GPU_COMPUTE_PIPELINE") i32 (i32.const 5))
  (global (export "DOLLY_GPU_BIND_GROUP") i32 (i32.const 6))
  (global (export "DOLLY_GPU_RENDER") i32 (i32.const 7))
  (global (export "DOLLY_GPU_COMPUTE") i32 (i32.const 8))
  (global (export "DOLLY_GPU_COPY_BUFFER") i32 (i32.const 9))
  (global (export "DOLLY_GPU_MAP_READ") i32 (i32.const 10))
  (global (export "DOLLY_GPU_UNMAP") i32 (i32.const 11))
  (global (export "DOLLY_GPU_RELEASE") i32 (i32.const 12))
  (global (export "DOLLY_GPU_SUBMIT") i32 (i32.const 13))
  (global (export "DOLLY_GPU_VERTEX_PIPELINE") i32 (i32.const 14))
  (global (export "DOLLY_GPU_RENDER_VERTEX") i32 (i32.const 15))

  (global (export "DOLLY_GPU_COMPUTE_CONSTANTS") i32 (i32.const 16))
  (global (export "DOLLY_GPU_CAPTURE_FRAME") i32 (i32.const 17))
  (global (export "DOLLY_GPU_FEATURE_CAPTURE_FRAME") i32 (i32.const 16))
  (global (export "DOLLY_GPU_FEATURE_SURFACE_BGRA") i32 (i32.const 32))

  ;; Additive graphics records. Clients must test FEATURE_TEXTURE_RENDER first.
  (global (export "DOLLY_GPU_FEATURE_TEXTURE_RENDER") i32 (i32.const 64))
  (global (export "DOLLY_GPU_FEATURE_TEXTURE_BC") i32 (i32.const 256))
  (global (export "DOLLY_GPU_FEATURE_VERTEX_F16") i32 (i32.const 512))
  (global (export "DOLLY_GPU_CREATE_TEXTURE") i32 (i32.const 18))
  (global (export "DOLLY_GPU_WRITE_TEXTURE") i32 (i32.const 19))
  (global (export "DOLLY_GPU_CREATE_SAMPLER") i32 (i32.const 20))
  (global (export "DOLLY_GPU_GRAPHICS_PIPELINE") i32 (i32.const 21))
  (global (export "DOLLY_GPU_RESOURCE_GROUP") i32 (i32.const 22))
  (global (export "DOLLY_GPU_BEGIN_RENDER_PASS") i32 (i32.const 23))
  (global (export "DOLLY_GPU_END_RENDER_PASS") i32 (i32.const 24))
  (global (export "DOLLY_GPU_DRAW_MESH") i32 (i32.const 25))
  (global (export "DOLLY_GPU_VIEWPORT") i32 (i32.const 26))

  ;; Explicit records: texture views, bind group and pipeline layouts, whole
  ;; pipeline descriptors, copies and pass state, for a client that keeps
  ;; WebGPU's object model (Godot's RenderingDevice). Clients must test
  ;; FEATURE_EXPLICIT first; LIMITS reports what the device admits.
  (global (export "DOLLY_GPU_FEATURE_EXPLICIT") i32 (i32.const 1024))
  (global (export "DOLLY_GPU_LIMITS") i32 (i32.const 8))
  (global (export "DOLLY_GPU_BATCH_CONTINUE") i32 (i32.const 1))
  (global (export "DOLLY_GPU_MAX_LAYOUT_ENTRIES") i32 (i32.const 128))
  (global (export "DOLLY_GPU_CREATE_VIEW") i32 (i32.const 27))
  (global (export "DOLLY_GPU_CREATE_BIND_GROUP_LAYOUT") i32 (i32.const 28))
  (global (export "DOLLY_GPU_CREATE_PIPELINE_LAYOUT") i32 (i32.const 29))
  (global (export "DOLLY_GPU_CREATE_BIND_GROUP") i32 (i32.const 30))
  (global (export "DOLLY_GPU_CREATE_RENDER_PIPELINE") i32 (i32.const 31))
  (global (export "DOLLY_GPU_CREATE_COMPUTE_PIPELINE") i32 (i32.const 32))
  (global (export "DOLLY_GPU_CREATE_QUERY_SET") i32 (i32.const 33))
  (global (export "DOLLY_GPU_COPY_BUFFER_TO_TEXTURE") i32 (i32.const 34))
  (global (export "DOLLY_GPU_COPY_TEXTURE_TO_BUFFER") i32 (i32.const 35))
  (global (export "DOLLY_GPU_COPY_TEXTURE_TO_TEXTURE") i32 (i32.const 36))
  (global (export "DOLLY_GPU_CLEAR_BUFFER") i32 (i32.const 37))
  (global (export "DOLLY_GPU_WRITE_TIMESTAMP") i32 (i32.const 38))
  (global (export "DOLLY_GPU_RESOLVE_QUERY_SET") i32 (i32.const 39))
  (global (export "DOLLY_GPU_BEGIN_VIEW_PASS") i32 (i32.const 40))
  (global (export "DOLLY_GPU_BEGIN_COMPUTE_PASS") i32 (i32.const 41))
  (global (export "DOLLY_GPU_END_COMPUTE_PASS") i32 (i32.const 42))
  (global (export "DOLLY_GPU_SET_PIPELINE") i32 (i32.const 43))
  (global (export "DOLLY_GPU_SET_BIND_GROUP") i32 (i32.const 44))
  (global (export "DOLLY_GPU_SET_VERTEX_BUFFER") i32 (i32.const 45))
  (global (export "DOLLY_GPU_SET_INDEX_BUFFER") i32 (i32.const 46))
  (global (export "DOLLY_GPU_DRAW") i32 (i32.const 47))
  (global (export "DOLLY_GPU_DRAW_INDEXED") i32 (i32.const 48))
  (global (export "DOLLY_GPU_DRAW_INDIRECT") i32 (i32.const 49))
  (global (export "DOLLY_GPU_DRAW_INDEXED_INDIRECT") i32 (i32.const 50))
  (global (export "DOLLY_GPU_SET_BLEND_CONSTANT") i32 (i32.const 51))
  (global (export "DOLLY_GPU_SET_STENCIL_REFERENCE") i32 (i32.const 52))
  (global (export "DOLLY_GPU_DISPATCH") i32 (i32.const 53))
  (global (export "DOLLY_GPU_DISPATCH_INDIRECT") i32 (i32.const 54))
  (global (export "DOLLY_GPU_IMPORT") i32 (i32.const 55))
  (global (export "DOLLY_GPU_MAX_IMPORTS") i32 (i32.const 64))

  ;; A device leased per process: each call is a packet, a
  ;; dolly_device_header (runtime.h) and the body below, answered in a
  ;; reply slot of dolly-supervisor-0.wat. Sizes in brackets are of bodies.
  ;; A lease is in slot (scope-1)%56. All fields are little-endian.
  ;; OPEN body: u32 width,height,flags,reserved. Flag OPEN_OFFSCREEN, with width and
  ;; height 0: a surface the page never shows, drawn into a texture of its own;
  ;; each SUBMIT that presents keeps its frame, rows of width*4 bytes rounded up
  ;; to 256 in the surface's format, in one of two buffers mapped once copied (not
  ;; while the older one still maps). READ of handle 0 at offset 0 reads the newest
  ;; frame mapped, waiting while none is, then the same frame. The texture and both
  ;; buffers count in the scope's bytes. Reply: u64 scope, u32 width,height, then
  ;; at most 240 UTF-8 bytes of the device's name (no terminating NUL). Browsers
  ;; return the adapter's vendor and architecture as the browser tells every page
  ;; (Firefox tells neither), else "WebGPU"; never its description.
  ;; BATCH body: u32 count,flags then count records, each 8-byte aligned. Flag
  ;; BATCH_CONTINUE (FEATURE_EXPLICIT) keeps the batch's encoder, and a pass open
  ;; in it, for the scope's next BATCH; SUBMIT ends it. Other flags are zero.
  ;; Record prefix: u32 opcode,bytes including prefix. Reserved fields are zero.
  ;; BUFFER[32]: u64 id,size; u32 WebGPU usage,reserved.
  ;; WRITE[32+n]: u64 id,offset; u32 data_offset,data_bytes; inline bytes.
  ;; SHADER[24+n]: u64 id; u32 code_bytes,reserved; inline UTF-8 WGSL.
  ;; RENDER_PIPELINE[40+n]: u64 id,shader; u32 topology,blend,vs_bytes,fs_bytes;
  ;; UTF-8 entry names. topology:0 triangle-list,1 triangle-strip; blend:0 opaque,
  ;; 1 premultiplied alpha,2 additive. Native descriptors/extension chains absent.
  ;; COMPUTE_PIPELINE[32+n]: u64 id,shader; u32 entry_bytes,reserved; UTF-8 entry.
  ;; COMPUTE_CONSTANTS[32+n]: COMPUTE_PIPELINE prefix, count replaces reserved.
  ;; Entry UTF-8 padded to 8, then <=16 constants: u32 name_bytes,reserved;
  ;; f64 finite_value; UTF-8 name padded to 8. Names <=64 bytes, unique.
  ;; VERTEX_PIPELINE[48+16*a+n]: RENDER_PIPELINE prefix through fs_bytes, then
  ;; u32 stride,attribute_count<=8; attributes: u32 location,components,offset,
  ;; reserved. Components 2/3/4 mean float32x2/x3/x4; one per-vertex buffer.
  ;; Vertex/fragment entry names follow the attributes. Stride <=2048, multiple 4.
  ;; BIND_GROUP[32+24*n]: u64 id,pipeline; u32 count,reserved; consecutive bindings
  ;; contain u64 buffer,offset,size. Group zero; pipeline supplies the layout.
  ;; At most DOLLY_GPU_MAX_BINDINGS entries; WebGPU device limits also apply.
  ;; RENDER[64]: u64 pipeline,group; u32 vertices,instances,width,height;
  ;; f32 clear_rgba[4]; u32 clear,reserved. Target is the designated Dolly surface.
  ;; RENDER_VERTEX[88]: RENDER followed by u64 vertex_buffer,offset,size.
  ;; COMPUTE[40]: u64 pipeline,group; u32 x,y,z,reserved.
  ;; COPY[48]: u64 source,dest,source_offset,dest_offset,bytes.
  ;; CAPTURE_FRAME[32]: u64 destination_buffer; u32 x,y,width,height.
  ;; Copies the current batch's rendered surface rectangle, before SUBMIT, to
  ;; buffer offset zero. Four bytes/pixel, row stride ceil(width*4/256)*256.
  ;; Surface lease required; no other surfaces or browser content are accessible.
  ;; MAP_READ[32]: u64 buffer,offset,bytes. The buffer's next READ waits until it is mapped.
  ;; UNMAP/RELEASE[16]: u64 object. SUBMIT[8]: finish/submit this batch's encoder.
  ;; TEXTURE[48]: u64 id; u32 width,height,layers,mips,format,usage; u64 reserved.
  ;; Layers 1 or 6; cube faces must be square. Dimensions <=8192 and device limit.
  ;; Formats: 1 RGBA8unorm,2 RGBA8unorm-sRGB,3 R8unorm,4 RG8unorm,
  ;; 5 depth24plus-stencil8,6 depth32float; FEATURE_TEXTURE_BC adds
  ;; 7 BC1-RGBAunorm,8 BC2-RGBAunorm,9 BC3-RGBAunorm (4x4 blocks,8/16/16 bytes).
  ;; BC base dimensions must be multiples of 4; render attachments are absent.
  ;; Texture usage is WebGPU usage bits
  ;; COPY_SRC=1,COPY_DST=2,TEXTURE_BINDING=4,RENDER_ATTACHMENT=16; storage absent.
  ;; All mip/layer bytes are counted with the page's other GPU bytes, which the device
  ;; bounds (ENOMEM; depth 4 bytes/pixel; BC mip dimensions rounded to blocks).
  ;; Samples always 1.
  ;; WRITE_TEXTURE[48+n]: u64 id; u32 mip,layer,x,y,width,height,data_bytes,
  ;; reserved; tightly packed rows of native format bytes. Depth uploads absent.
  ;; BC coordinates/extents are multiples of 4 physical texels, including the
  ;; rounded extent of sub-4x4 mips. Rows contain compressed blocks.
  ;; SAMPLER[48]: u64 id; u32 min,mag,mip,address_u/v/w,compare,anisotropy.
  ;; Filters 0 nearest/1 linear; addresses 0 clamp/1 repeat/2 mirror-repeat;
  ;; compare 0 absent,1 never,2 less,3 equal,4 less-equal,5 greater,6 not-equal,
  ;; 7 greater-equal,8 always. Anisotropy 1..16; >1 requires all filters linear.
  ;; GRAPHICS_PIPELINE[112+16*(b+a)]: u64 id,vertex_shader,fragment_shader;
  ;; u32 color_format(0 surface),depth_format(0 absent),topology,cull,front_face,
  ;; depth_compare,depth_write; i32 depth_bias; f32 depth_slope,depth_clamp;
  ;; u32 color_mask,blend_enabled,color_op,src_color,dst_color,alpha_op,src_alpha,
  ;; dst_alpha,buffer_count<=8,attribute_count<=16. Entry points are "main".
  ;; Topology 0 triangles/1 triangle-strip(uint16 indices)/2 lines/3 points;
  ;; cull 0 none/1 front/2 back; front 0 CCW/1 CW. Compare as SAMPLER except 0.
  ;; Blend ops 0 add/1 subtract/2 reverse-subtract/3 min/4 max. Factors 0 zero,
  ;; 1 one,2 src,3 one-minus-src,4 dst,5 one-minus-dst,6 src-alpha,
  ;; 7 one-minus-src-alpha,8 dst-alpha,9 one-minus-dst-alpha,10 src-alpha-saturated.
  ;; Buffers: u32 stride<=2048,step(0 vertex/1 instance),reserved[2].
  ;; Attributes: u32 buffer_slot,location,format,offset. Formats 1..4 float32x1..4,
  ;; 5 unorm8x4,6 snorm8x4,7 uint8x4,8 sint8x4,9 unorm16x2,10 unorm16x4,
  ;; 11 uint16x2,12 uint16x4. FEATURE_VERTEX_F16 adds 13 float16x2,14 float16x4.
  ;; Layout and locations must be unique/in bounds.
  ;; RESOURCE_GROUP[32+32*n]: u64 id,pipeline; u32 group_index<4,count<=16;
  ;; entries: u32 binding,kind; u64 resource,offset,size. Kind 0 buffer (range),
  ;; 1 texture2d,2 textureCube,3 sampler (offset/size zero). No host handles.
  ;; BEGIN_RENDER_PASS[64]: u64 color_texture(0 surface),depth_texture(0 absent);
  ;; u32 width,height,color_clear,depth_clear; f32 clear_rgba[4],clear_depth;
  ;; u32 clear_stencil. Exact attachment dimensions; clear flags 0 load/1 clear.
  ;; One color attachment, optional depth/stencil, store all; samples always 1.
  ;; END_RENDER_PASS[8]. Passes cannot nest or cross a packet/submit boundary.
  ;; DRAW_MESH[80+8*g+24*b]: u64 pipeline,index_buffer,index_offset,index_size;
  ;; u32 count,instances,first; i32 base_vertex; u32 first_instance,index_format,
  ;; group_count<=4,buffer_count<=8; u64 reserved. Index format 0 absent/1 u16/2 u32.
  ;; Followed by group handles (distinct group indices), then vertex buffers:
  ;; u64 buffer,offset,size. Count*instances <=4M; only within a render pass.
  ;; VIEWPORT[48]: f32 x,y,width,height,min_depth,max_depth; u32 scissor_x/y/w/h.
  ;; Top-left origin, within current attachment; viewport/scissor reset on BEGIN.
  ;; Queue writes occur before submitted encoders; use distinct uniform ranges
  ;; or submit before overwriting data consumed by earlier draws. Release only
  ;; after submit. No shader-selected network, host images or canvas handles.
  ;; SHOW[8]: u32 shown,reserved. An offscreen surface's frames go to the page while
  ;; shown is 1, as an open surface's do, over the display (its program's window
  ;; covers the screen); none are kept for READ then. 0 keeps them again. Shown
  ;; SHOW_NEWEST (2), each present is done at the page's next frame with all before
  ;; it, not one a page frame: a program that paces itself (a window manager) may
  ;; present faster than the page shows, the page showing the newest. EINVAL
  ;; for a scope without an offscreen surface. Scope close and process exit end it.
  ;; WAIT body empty: queue completion, not packet admission. READ body: u64
  ;; mapped_buffer,relative_offset,bytes<=262144; buffer 0 is an offscreen
  ;; surface's newest kept frame mapped (EINVAL without one). CLOSE body empty.
  ;; INFO body empty, 80-byte reply: u32 timestamp_available,max_bindings;
  ;; u64 max_buffer_bytes,max_total_bytes; f64 last_gpu_ms,total_gpu_ms;
  ;; u64 gpu_samples; f64 total_provider_ms; u64 frames,dispatches,allocated_bytes.
  ;; CAPABILITIES body empty, 128-byte reply: u32 features,max_objects;
  ;; u64 max_buffer_bytes,max_total_bytes,max_storage_binding_bytes;
  ;; u32 min_uniform_alignment,min_storage_alignment,max_workgroup_storage,
  ;; max_invocations,max_workgroup_x/y/z,max_workgroups_per_dimension,
  ;; max_bindings,max_storage_buffers,max_uniform_buffers,max_bind_groups;
  ;; u64 max_uniform_binding_bytes; u32 subgroup_min/max; 32 reserved zero bytes.
  ;; Feature bits: 1 shader-f16, 2 subgroups, 4 packed_4x8_integer_dot_product,
  ;; 8 timestamp-query, 16 frame capture, 32 surface bytes BGRA8 (else RGBA8),
  ;; 64 texture/depth/indexed rendering records 18..26, 128 batches up to
  ;; DOLLY_GPU_MAX_COMMANDS records (otherwise at most 256). Packet bytes unchanged.
  ;; 256 admits BC1/BC2/BC3 compressed texture formats 7..9.
  ;; 512 admits float16 vertex formats 13..14, including conversion to f32.
  ;; Limits describe the admitted device, not native pointers.
  ;;
  ;; FEATURE_EXPLICIT records. Handles name only this scope's objects; the
  ;; provider checks layouts, enumerations and handle kinds, and WebGPU
  ;; validates the rest after the batch is answered: its first error fails the
  ;; scope's next WAIT with EINVAL (ENOMEM when out of memory).
  ;; Enumerations shared below: VIEW_DIMENSION 1 1d,2 2d,3 2d-array,4 cube,
  ;; 5 cube-array,6 3d; ASPECT 0 all,1 stencil-only,2 depth-only; COMPARE as
  ;; SAMPLER's 1..8; LOAD 0 load,1 clear; STORE 0 store,1 discard.
  ;; TEXTURE: the reserved u64 is u32 dimension (0 two-dimensional, layers 1 or
  ;; 6, as above; 1 one-, 2 two-, 3 three-dimensional, layers then being array
  ;; layers or depth), u16 samples (0 or 1, or 4 for a two-dimensional texture
  ;; of one mip and layer), u16 view_format (0, or format's sRGB or linear
  ;; partner). Usage adds STORAGE_BINDING=8 for dimensions 1..3; formats continue:
  ;; 10 r8snorm,11 r8uint,12 r8sint,13 r16uint,14 r16sint,15 r16float,
  ;; 16 rg8snorm,17 rg8uint,18 rg8sint,19 r32uint,20 r32sint,21 r32float,
  ;; 22 rg16uint,23 rg16sint,24 rg16float,25 rgba8snorm,26 rgba8uint,
  ;; 27 rgba8sint,28 bgra8unorm,29 bgra8unorm-srgb,30 rgb9e5ufloat,
  ;; 31 rgb10a2uint,32 rgb10a2unorm,33 rg11b10ufloat,34 rg32uint,35 rg32sint,
  ;; 36 rg32float,37 rgba16uint,38 rgba16sint,39 rgba16float,40 rgba32uint,
  ;; 41 rgba32sint,42 rgba32float,43 stencil8,44 depth16unorm,
  ;; 45 depth32float-stencil8 (its feature); FEATURE_TEXTURE_BC adds
  ;; 46 bc1-rgba-unorm-srgb,47 bc2-rgba-unorm-srgb,48 bc3-rgba-unorm-srgb,
  ;; 49 bc4-r-unorm,50 bc4-r-snorm,51 bc5-rg-unorm,52 bc5-rg-snorm,
  ;; 53 bc6h-rgb-ufloat,54 bc6h-rgb-float,55 bc7-rgba-unorm,56 bc7-rgba-unorm-srgb;
  ;; LIMITS feature texture-formats-tier1 adds 57 r16unorm,58 r16snorm,
  ;; 59 rg16unorm,60 rg16snorm,61 rgba16unorm,62 rgba16snorm. A view in an sRGB
  ;; format leaves out its texture's STORAGE_BINDING usage.
  ;; The count holds every mip, layer, depth slice and sample at the format's
  ;; block size (stencil8 1, depth16unorm 2 and depth32float-stencil8 8 bytes).
  ;; SAMPLER[56]: SAMPLER[48], then f32 lod_min_clamp,lod_max_clamp (finite,
  ;; 0 <= min <= max). Vertex formats continue: 15 uint8x2,16 sint8x2,
  ;; 17 unorm8x2,18 snorm8x2,19 sint16x2,20 sint16x4,21 snorm16x2,22 snorm16x4,
  ;; 23 uint32,24 uint32x2,25 uint32x3,26 uint32x4,27 sint32,28 sint32x2,
  ;; 29 sint32x3,30 sint32x4,31 unorm10-10-10-2. Blend factors continue:
  ;; 11 constant,12 one-minus-constant.
  ;; CREATE_VIEW[56]: u64 id,texture; u32 format(0 the texture's),dimension
  ;; (0 the texture's default, else VIEW_DIMENSION),aspect,base_mip,mip_count,
  ;; base_layer,layer_count (counts 0: the rest),swizzle. Swizzle bytes are red,
  ;; green,blue,alpha, each 0 r,1 g,2 b,3 a,4 zero,5 one; other than 0x03020100
  ;; it needs LIMITS feature texture-component-swizzle.
  ;; CREATE_BIND_GROUP_LAYOUT[24+32*n]: u64 id; u32 count<=MAX_LAYOUT_ENTRIES,
  ;; reserved; entries: u32 binding,visibility (1 vertex,2 fragment,4 compute),
  ;; type,a,b,c; u64 min_binding_size. Type 1 uniform, 2 storage, 3 read-only
  ;; storage buffer (a 1: dynamic offset); 4 filtering, 5 non-filtering,
  ;; 6 comparison sampler; 7 texture (a sample type 1 float,2 unfilterable-
  ;; float,3 depth,4 sint,5 uint; b VIEW_DIMENSION; c 1 multisampled); 8 storage
  ;; texture (a access 1 write-only,2 read-only,3 read-write; b VIEW_DIMENSION;
  ;; c format). Unused fields are zero; bindings are unique.
  ;; CREATE_PIPELINE_LAYOUT[24+8*n]: u64 id; u32 count<=8,reserved; u64
  ;; bind group layouts, one per group index.
  ;; CREATE_BIND_GROUP[32+32*n]: u64 id,layout; u32 count<=MAX_LAYOUT_ENTRIES,
  ;; reserved; entries: u32 binding,kind (0 buffer,1 sampler,2 view); u64
  ;; resource,offset,size (a buffer's range; zero otherwise).
  ;; CREATE_RENDER_PIPELINE[160+40*t+16*(b+a+c)+n]: u64 id,layout,vertex_shader,
  ;; fragment_shader (0 none); u32 topology (0 triangle-list,1 triangle-strip,
  ;; 2 line-list,3 line-strip,4 point-list),strip_index_format (0 none,1 uint16,
  ;; 2 uint32),front_face (0 ccw,1 cw),cull (0 none,1 front,2 back),
  ;; unclipped_depth (its feature),depth_format (0 none, or 5,6,43,44,45),
  ;; depth_write,depth_compare; stencil front then back: compare,fail_op,
  ;; depth_fail_op,pass_op (0 keep,1 zero,2 replace,3 invert,4 increment-clamp,
  ;; 5 decrement-clamp,6 increment-wrap,7 decrement-wrap); u32 stencil_read_mask,
  ;; stencil_write_mask; i32 depth_bias; f32 slope,clamp; u32 samples (1 or 4),
  ;; sample_mask,alpha_to_coverage,target_count<=8,buffer_count<=16,
  ;; attribute_count<=32,constant_count<=64,vertex_entry_bytes,
  ;; fragment_entry_bytes (each <=64). Then targets: u32 format (0 the surface's),
  ;; write_mask,blend,color_op,color_src,color_dst,alpha_op,alpha_src,
  ;; alpha_dst,absent (1: no target at this location, its other fields zero);
  ;; vertex buffers: u32 stride,step (0 vertex,1 instance),reserved[2]; attributes: u32 buffer_slot,location,format,offset;
  ;; override constants: u32 id,stages (1 vertex,2 fragment: the modules that
  ;; declare it); f64 finite value; then the vertex and fragment entry names,
  ;; padded to 8.
  ;; CREATE_COMPUTE_PIPELINE[40+16*c+n]: u64 id,layout,shader; u32
  ;; constant_count<=64,entry_bytes<=64; constants: u32 id,reserved; f64 finite
  ;; value; entry name.
  ;; CREATE_QUERY_SET[24]: u64 id; u32 count<=4096,reserved. Timestamps, under
  ;; LIMITS feature timestamp-query; resolved values are nanoseconds.
  ;; Outside passes, in an encoder:
  ;; COPY_BUFFER_TO_TEXTURE[72] and COPY_TEXTURE_TO_BUFFER[72]: u64 buffer,
  ;; buffer_offset; u32 bytes_per_row (a multiple of 256),rows_per_image; u64
  ;; texture; u32 mip,aspect,x,y,z,width,height,depth (z/depth: layers or slices).
  ;; COPY_TEXTURE_TO_TEXTURE[72]: u64 source,destination; u32 source_mip,x,y,z,
  ;; destination_mip,x,y,z,width,height,depth,reserved.
  ;; CLEAR_BUFFER[32]: u64 buffer,offset,size. WRITE_TIMESTAMP[24]: u64
  ;; query_set; u32 index,reserved. RESOLVE_QUERY_SET[40]: u64 query_set; u32
  ;; first,count; u64 destination_buffer,offset (a multiple of 256).
  ;; BEGIN_VIEW_PASS[64+40*n]: u64 depth_view (0 none); u32 color_count<=8,
  ;; width,height (the surface's when a colour attachment is the surface, else
  ;; zero),depth_load,depth_store,depth_read_only; f32 depth_clear; u32
  ;; stencil_load,stencil_store,stencil_read_only,stencil_clear,absent (bit i:
  ;; colour i is none, its entry zero). Then colours: u64 view (0 the surface),
  ;; resolve_view (0 none); u32 load,store; f32 clear_rgba[4]. Read-only and
  ;; stencil-less aspects ignore their ops.
  ;; Inside it: SET_PIPELINE, SET_BIND_GROUP, SET_VERTEX_BUFFER,
  ;; SET_INDEX_BUFFER, the four draws, VIEWPORT, SET_BLEND_CONSTANT,
  ;; SET_STENCIL_REFERENCE and END_RENDER_PASS.
  ;; BEGIN_COMPUTE_PASS[8] and END_COMPUTE_PASS[8]; inside: SET_PIPELINE,
  ;; SET_BIND_GROUP, DISPATCH, DISPATCH_INDIRECT.
  ;; SET_PIPELINE[16]: u64 pipeline (the pass's kind). SET_BIND_GROUP[24+4*n]:
  ;; u64 group; u32 index,offset_count<=16; u32 dynamic offsets; padded to 8.
  ;; SET_VERTEX_BUFFER[40]: u64 buffer; u32 slot,reserved; u64 offset,size.
  ;; SET_INDEX_BUFFER[40]: u64 buffer; u32 format (1 uint16,2 uint32),reserved;
  ;; u64 offset,size. DRAW[24]: u32 vertices,instances,first_vertex,
  ;; first_instance. DRAW_INDEXED[32]: u32 indices,instances,first_index; i32
  ;; base_vertex; u32 first_instance,reserved. DRAW_INDIRECT[24],
  ;; DRAW_INDEXED_INDIRECT[24], DISPATCH_INDIRECT[24]: u64 buffer,offset.
  ;; SET_BLEND_CONSTANT[24]: f32 rgba. SET_STENCIL_REFERENCE[16]: u32
  ;; reference,reserved. DISPATCH[24]: u32 x,y,z,reserved. IMPORT[32]: u64
  ;; id,handle,bytes: the scope's object id is the buffer HANDLE names, another
  ;; live scope's of this device (scope << 32 | buffer, a window's surface): the
  ;; same buffer, at least bytes long, counted once until its last holder releases
  ;; it or closes; at most MAX_IMPORTS a scope (ENOSPC), EBADF for another handle.
  ;; LIMITS body empty, 280-byte reply: u64 features, then u64 each:
  ;; maxTextureDimension1D,2D,3D,maxTextureArrayLayers,maxBindGroups,
  ;; maxBindingsPerBindGroup,maxDynamicUniformBuffersPerPipelineLayout,
  ;; maxDynamicStorageBuffersPerPipelineLayout,maxSampledTexturesPerShaderStage,
  ;; maxSamplersPerShaderStage,maxStorageBuffersPerShaderStage,
  ;; maxStorageTexturesPerShaderStage,maxUniformBuffersPerShaderStage,
  ;; maxUniformBufferBindingSize,maxStorageBufferBindingSize,
  ;; minUniformBufferOffsetAlignment,minStorageBufferOffsetAlignment,
  ;; maxVertexBuffers,maxBufferSize,maxVertexAttributes,
  ;; maxVertexBufferArrayStride,maxInterStageShaderVariables,
  ;; maxColorAttachments,maxColorAttachmentBytesPerSample,
  ;; maxComputeWorkgroupStorageSize,maxComputeInvocationsPerWorkgroup,
  ;; maxComputeWorkgroupSizeX,Y,Z,maxComputeWorkgroupsPerDimension,
  ;; maxStorageBuffersInVertexStage,maxStorageBuffersInFragmentStage,
  ;; maxStorageTexturesInVertexStage,maxStorageTexturesInFragmentStage, as the
  ;; device was granted them. Features: 1 depth-clip-control,
  ;; 2 depth32float-stencil8,4 texture-compression-bc,8 timestamp-query,
  ;; 16 indirect-first-instance,32 shader-f16,64 rg11b10ufloat-renderable,
  ;; 128 float32-filterable,256 float32-blendable,512 subgroups,
  ;; 1024 texture-component-swizzle,2048 texture-formats-tier1,
  ;; 4096 texture-formats-tier2,8192 clip-distances,16384 primitive-index (a
  ;; shader asks for these two with enable).
  ;; GPU timestamps are optional, asynchronously sampled per submitted encoder;
  ;; zero samples means unavailable/pending. They include passes, not CPU work.
  ;; One encoder per batch unless continued, explicit SUBMIT. No replay or
  ;; rollback: structural rejection precedes execution; later GPU errors can
  ;; leave earlier writes/resources alive. Returned diagnostics are bounded.
  ;;
  ;; The provider has private admission/resource limits, independent of state.
  ;; Asynchronous completion wakes the supervisor without polling RAF.
  ;; Revocation does not release host credits until outstanding GPU work settles.
)
