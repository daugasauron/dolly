#include <dolly/gpu.h>
#include <dolly/host.h>

DOLLY_HOST_REQUIRE(gpu, 0, DOLLY_GPU_ABI_DIGEST);
#include <dolly/runtime.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void u32(void *p, size_t at, uint32_t n) { memcpy((char *)p+at,&n,4); }
static void u64(void *p, size_t at, uint64_t n) { memcpy((char *)p+at,&n,8); }
static int request(dolly_gpu *g, unsigned operation, void *packet, size_t bytes, void *reply, size_t capacity) {
  int64_t result=dolly_device_request(DOLLY_GPU_PROCESS_OP,DOLLY_GPU_VERSION,operation,DOLLY_GPU_CLOSE,
    g->scope,&g->sequence,packet,bytes,reply,capacity);
  if(result<0) { errno=(int)-result;return -1; }
  return (int)result;
}
static int call(dolly_gpu *g, unsigned operation, size_t bytes) {
  return request(g,operation,g->packet,bytes,g->reply,sizeof(g->reply));
}

/* The scope whose frames go to the program's window (dolly_gpu_window_frame): its surface is
 * offscreen, and after each batch that presents, the frame is read back (READ of handle 0) into
 * pixels, in requests of the library's own, which leave the program's packet and reply alone. */
static struct {
  dolly_gpu *g;
  uint32_t width, height, drawn;
  int bgra, shown;
  unsigned char *pixels;
  size_t capacity;
  unsigned char packet[56], reply[DOLLY_GPU_REPLY_BYTES];
} window;

/* Notes what the batch draws on the surface: a pass on it (color or view 0) and its size. */
static void window_scan(dolly_gpu *g) {
  for(size_t at=40;at+8<=g->length;) {
    uint32_t opcode,bytes,color_count,absent;uint64_t color;
    memcpy(&opcode,g->packet+at,4);memcpy(&bytes,g->packet+at+4,4);
    unsigned char *p=g->packet+at;
    if(opcode==DOLLY_GPU_RENDER) { memcpy(&window.width,p+32,4);memcpy(&window.height,p+36,4);window.drawn=1; }
    else if(opcode==DOLLY_GPU_BEGIN_RENDER_PASS) {
      memcpy(&color,p+8,8);
      if(!color) { memcpy(&window.width,p+24,4);memcpy(&window.height,p+28,4);window.drawn=1; }
    } else if(opcode==DOLLY_GPU_BEGIN_VIEW_PASS) {
      memcpy(&color_count,p+16,4);memcpy(&absent,p+60,4);
      for(uint32_t i=0;i<color_count && 64+i*40+8<=bytes;i++) {
        memcpy(&color,p+64+i*40,8);
        if(!color && !(absent>>i&1)) { memcpy(&window.width,p+20,4);memcpy(&window.height,p+24,4);window.drawn=1; }
      }
    } else if(opcode==DOLLY_GPU_SUBMIT && window.drawn) window.drawn=2;
    if(bytes<8) break;
    at+=bytes;
  }
}
/* After a batch that presented: the frame, read back and handed to the window. While the window
 * covers the screen with nothing over it (dolly_gpu_window_covers), the page shows the surface
 * itself (SHOW): no read-back, and the window gets no frame. */
static void window_present(dolly_gpu *g) {
  if(window.drawn!=2) return;
  window.drawn=0;
  const int covers=dolly_gpu_window_covers && dolly_gpu_window_covers();
  if(covers!=window.shown) {
    memset(window.packet,0,sizeof(window.packet));u32(window.packet,32,covers);
    if(request(g,DOLLY_GPU_SHOW,window.packet,40,window.reply,sizeof(window.reply))>=0) window.shown=covers;
  }
  if(window.shown) return;
  const size_t stride=(window.width*4+255)/256*256,size=stride*window.height;
  if(size>window.capacity) {
    unsigned char *grown=realloc(window.pixels,size);
    if(!grown) return;
    window.pixels=grown;window.capacity=size;
  }
  for(size_t done=0;done<size;) {
    size_t n=size-done<sizeof(window.reply)?size-done:sizeof(window.reply);
    memset(window.packet,0,sizeof(window.packet));u64(window.packet,40,done);u64(window.packet,48,n);
    if(request(g,DOLLY_GPU_READ,window.packet,sizeof(window.packet),window.reply,sizeof(window.reply))!=(int)n) return;
    memcpy(window.pixels+done,window.reply,n);
    done+=n;
  }
  dolly_gpu_window_frame(window.pixels,window.width,window.height,stride,window.bgra);
}

int dolly_gpu_open(dolly_gpu *g, uint32_t width, uint32_t height) {
  const int offscreen=width && height && dolly_gpu_window_frame && dolly_gpu_window_frame(NULL,0,0,0,0);
  memset(g,0,sizeof(*g));u32(g->packet,32,offscreen?0:width);u32(g->packet,36,offscreen?0:height);
  u32(g->packet,40,offscreen?DOLLY_GPU_OPEN_OFFSCREEN:0);
  int n=call(g,DOLLY_GPU_OPEN,48);
  if(n>=16) memcpy(&g->scope,g->reply,8);
  else if(n>=0) {errno=EPROTO;return -1;}
  if(n>=16 && offscreen) {
    // The surface is the program's still: its size as it asked, and the frame's byte order.
    u32(g->reply,8,width);u32(g->reply,12,height);
    unsigned char reply[128],packet[32];
    uint32_t features=0;
    if(request(g,DOLLY_GPU_CAPABILITIES,packet,sizeof(packet),reply,sizeof(reply))>=4) memcpy(&features,reply,4);
    window.g=g;window.drawn=0;window.shown=0;window.bgra=!!(features&DOLLY_GPU_FEATURE_SURFACE_BGRA);
  }
  return n;
}
int dolly_gpu_close(dolly_gpu *g) {
  if(window.g==g) { window.g=NULL;free(window.pixels);window.pixels=NULL;window.capacity=0; }
  return call(g,DOLLY_GPU_CLOSE,32);
}
int dolly_gpu_wait(dolly_gpu *g) {return call(g,DOLLY_GPU_WAIT,32);}
int dolly_gpu_info(dolly_gpu *g) {return call(g,DOLLY_GPU_INFO,32);}
int dolly_gpu_capabilities(dolly_gpu *g) {return call(g,DOLLY_GPU_CAPABILITIES,32);}
int dolly_gpu_limits(dolly_gpu *g) {return call(g,DOLLY_GPU_LIMITS,32);}
int dolly_gpu_show(dolly_gpu *g, int shown) {u32(g->packet,32,(uint32_t)shown);u32(g->packet,36,0);return call(g,DOLLY_GPU_SHOW,40);}
int dolly_gpu_read(dolly_gpu *g, uint64_t buffer, uint64_t offset, uint64_t length) {
  u64(g->packet,32,buffer);u64(g->packet,40,offset);u64(g->packet,48,length);
  return call(g,DOLLY_GPU_READ,56);
}
void dolly_gpu_begin(dolly_gpu *g) { g->length=40;g->count=0;u32(g->packet,36,0); }
void *dolly_gpu_record(dolly_gpu *g, uint32_t opcode, size_t bytes) {
  bytes=(bytes+7)&~(size_t)7;
  if(bytes<8 || bytes>sizeof(g->packet)-g->length || g->count==DOLLY_GPU_MAX_COMMANDS) {
    fputs("GPU client packet capacity exceeded\n",stderr);abort();
  }
  void *p=g->packet+g->length;memset(p,0,bytes);g->length+=bytes;g->count++;
  u32(p,0,opcode);u32(p,4,bytes);return p;
}
static int batch(dolly_gpu *g) {
  if(window.g==g) window_scan(g);
  int n=call(g,DOLLY_GPU_BATCH,g->length);
  if(window.g==g && n>=0) window_present(g);
  return n;
}
int dolly_gpu_batch(dolly_gpu *g) {u32(g->packet,32,g->count);return batch(g);}
int dolly_gpu_continue(dolly_gpu *g) {u32(g->packet,32,g->count);u32(g->packet,36,DOLLY_GPU_BATCH_CONTINUE);return batch(g);}
void dolly_gpu_buffer(dolly_gpu *g,uint64_t id,uint64_t size,uint32_t usage) {
  void *p=dolly_gpu_record(g,DOLLY_GPU_CREATE_BUFFER,32);u64(p,8,id);u64(p,16,size);u32(p,24,usage);
}
void dolly_gpu_write(dolly_gpu *g,uint64_t id,const void *data,uint32_t size) {
  void *p=dolly_gpu_record(g,DOLLY_GPU_WRITE_BUFFER,32+size);u64(p,8,id);u32(p,24,32);u32(p,28,size);memcpy((char *)p+32,data,size);
}
void dolly_gpu_shader(dolly_gpu *g,uint64_t id,const char *code) {
  size_t n=strlen(code);void *p=dolly_gpu_record(g,DOLLY_GPU_CREATE_SHADER,24+n);
  u64(p,8,id);u32(p,16,n);memcpy((char *)p+24,code,n);
}
void dolly_gpu_pipeline(dolly_gpu *g,uint64_t id,uint64_t shader,const char *vs,const char *fs,uint32_t blend) {
  size_t a=strlen(vs),b=strlen(fs);void *p=dolly_gpu_record(g,DOLLY_GPU_RENDER_PIPELINE,40+a+b);
  u64(p,8,id);u64(p,16,shader);u32(p,28,blend);u32(p,32,a);u32(p,36,b);
  memcpy((char *)p+40,vs,a);memcpy((char *)p+40+a,fs,b);
}
void dolly_gpu_compute_pipeline(dolly_gpu *g,uint64_t id,uint64_t shader,const char *entry) {
  size_t n=strlen(entry);void *p=dolly_gpu_record(g,DOLLY_GPU_COMPUTE_PIPELINE,32+n);
  u64(p,8,id);u64(p,16,shader);u32(p,24,n);memcpy((char *)p+32,entry,n);
}
void dolly_gpu_group(dolly_gpu *g,uint64_t id,uint64_t pipeline,unsigned count,const uint64_t *buffers,const uint64_t *sizes) {
  void *p=dolly_gpu_record(g,DOLLY_GPU_BIND_GROUP,32+24*count);u64(p,8,id);u64(p,16,pipeline);u32(p,24,count);
  for(unsigned i=0;i<count;i++){u64(p,32+i*24,buffers[i]);u64(p,48+i*24,sizes[i]);}
}
void dolly_gpu_draw(dolly_gpu *g,uint64_t pipeline,uint64_t group,unsigned vertices,unsigned instances,unsigned width,unsigned height,int clear) {
  void *p=dolly_gpu_record(g,DOLLY_GPU_RENDER,64);u64(p,8,pipeline);u64(p,16,group);
  u32(p,24,vertices);u32(p,28,instances);u32(p,32,width);u32(p,36,height);u32(p,56,!!clear);
}
void dolly_gpu_dispatch(dolly_gpu *g,uint64_t pipeline,uint64_t group,unsigned x) {
  void *p=dolly_gpu_record(g,DOLLY_GPU_COMPUTE,40);u64(p,8,pipeline);u64(p,16,group);u32(p,24,x);u32(p,28,1);u32(p,32,1);
}
void dolly_gpu_copy(dolly_gpu *g,uint64_t src,uint64_t dst,uint64_t size) {
  void *p=dolly_gpu_record(g,DOLLY_GPU_COPY_BUFFER,48);u64(p,8,src);u64(p,16,dst);u64(p,40,size);
}
void dolly_gpu_map(dolly_gpu *g,uint64_t id,uint64_t size) {
  void *p=dolly_gpu_record(g,DOLLY_GPU_MAP_READ,32);u64(p,8,id);u64(p,24,size);
}
void dolly_gpu_submit(dolly_gpu *g) {dolly_gpu_record(g,DOLLY_GPU_SUBMIT,8);}
