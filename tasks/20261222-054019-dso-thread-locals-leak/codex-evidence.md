# A thread ends and its library storage stays live

[Session study](README.md) · [Separate issue in the browser's start handshake](threads.md)

**A long-lived Python process that imports the packaged NumPy and starts a new thread per job can keep 48 KiB per completed thread.** In the instrumented application, 256 jobs left 12 MiB in one allocator size class. The jobs could be pure Python once NumPy had been imported. Assigning all 256 array jobs to one new worker left one extra block. Terminating the process ends this lifetime.

This matters to a notebook, data service or plugin host that continually creates fresh threads. A persistent shell that repeatedly launches a short-lived command has a different lifetime. I found no evidence linking this to the owner's typing or window changes. Pi GPUI and Padu declare `threads@0` but their individual recipes at `75a684a7a` and `01369f9d6` do not declare `dso@0`. A surrounding workspace can offer both. A working diagnosis needs evidence that the affected process actually loaded a library with nonzero thread-local storage.

## What lives where

Dolly runs each thread with its own Wasm instance over process memory. A loaded shared object can need a private block for each thread. These are C and C++ thread-local variables, usually abbreviated TLS. Code and data shared by the process have different lifetimes.

1. `libc/musl/src/thread/dolly/pthread_create.c` sets up the new thread's main TLS block and thread pointer. Its call to `__dolly_dso_wait(NULL, 0, 0)` synchronizes the libraries before application code runs. This explains why a thread can incur the cost without calling the library.
2. The browser's `host/dso/process.mjs` replays a load at the recorded placement around line 490, invokes `initializeThreadLocals` around line 363 and requests a block at lines 192–198. Donna's `src/dso.rs` does the corresponding allocation and initialization at lines 782–805.
3. `host/dso/client.c` implements `__dolly_dso_allocate` with `posix_memalign` and zeroing. That routine also serves allocations that must outlive one thread. I found no matching per-thread ownership record for this particular block. Dropping a Worker or a Wasmtime store leaves process memory intact. The main executable's thread block is reclaimed separately by the join and detached paths.

I used the release-line kernel `b1669676…`, private browser copies and a local Donna executable with SHA-256 `cce1da1ee7981a3a38f351c511182a4088ba3ab09f13d4c9297b7747bb39e7ee`. The test runs ordinary guest code. No working repository, kernel or browser ABI changed. The NumPy packages and catalog survey use Dolly `ca6ac9516`.

## Isolated reproduction

The main thread loads one shared object and retains it throughout. Each child checks for zero-initialized storage, writes a nonzero marker every 4 KiB, saves the address and exits. There is one child at a time. The parent joins it before sampling the allocator. The census uses `mi_heap_visit_blocks(mi_heap_main(), true, …)` and tests whether the returned addresses fall in live blocks. A separate test with a deliberate free verifies that merely remembering a past address does not keep the allocation alive. The code counts a block at most once.

| Case | Donna | Chromium 156 | Firefox 155 |
|---|---:|---:|---:|
| 64 KiB plugin, 1,024 children | 1,024 matching blocks | 1,024 | 1,024 |
| Increase in matching allocator storage | 80 MiB | 80 MiB | 80 MiB |
| Same plugin loaded, children never call it | +1,024 live blocks | +1,024 | +256 in 256 starts |
| Plugin declares zero TLS | +0 in 1,024 starts | +0 in 1,024 | +0 in 256 |
| Child allocates and frees 64 KiB itself | 0 matches in 1,024 starts | 0 in 1,024 | 0 in 256 |
| Test-only reclamation after 1,024 joins | 0 matches | 0 | 0 |

The 64 KiB request occupied an 80 KiB allocator block. The 1,024-thread run increased live bytes from 249,352 to 84,135,432. The guest program break stayed at 281,870,336. That flat number could have hidden the entire problem. It is equally unsafe to treat 80 MiB of allocator storage as a measured increase in resident pages. Smaller blocks scale too. In Donna a 64-byte TLS object left 1,024 matching 64-byte blocks. The deliberately retained positive control left 1,024 blocks.

**Lifetime check.** In a second guest executable I added a call to `note_allocation(allocation, native_size)` immediately after zeroing in a private copy of `client.c`. In this one-plugin, one-child fixture any second allocation from the child is a test failure. A pthread key destructor calls the plugin again, verifies the marker and checks that the address has not changed. After a successful join the parent checks that the returned address belongs to the observed allocation. The control keeps it. The treatment frees the exact allocator base. In all three hosts the treatment returned to five live blocks and 249,352 bytes, and one TLS address served all 1,024 children. All destructors ran. **This is an experiment. The single-allocation assumption is invalid for a general loader.**

## Which packages could be affected

I looked at recipes declaring both host modules at `ca6ac9516`. Of 95 tracked recipe paths, 89 had local catalog snapshots. The other six were the nested analyst, classroom, coder, interview, office and data-pi projects. I read the snapshot record headers and inspected regular Wasm files named `*.so` or `*.so.*`. The comparison uses the module's exported `__tls_size` constant and its own file SHA-256. A test module with known sizes zero and 65,536 verified the decoder.

| Counted item | Total | Positive size | Zero | No exported size |
|---|---:|---:|---:|---:|
| Wasm records under those names in 29 images | 422 | 61 | 350 | 11 |
| Distinct module contents | 212 | 37 | 169 | 6 |

The two largest distinct modules are builds of NumPy's `_multiarray_umath`. Both request 45,112 bytes at alignment 16. One digest begins `d8cb29ba68` and appears in numpy, python-data and cyndi-sales. The other begins `946a2d5956` and appears in blender and blender-flyover. The remaining positive sizes are at most 160 bytes. A file in a snapshot proves neither that the app loads it nor that it creates short-lived threads. The survey excludes other filenames, future package installs and any module obtained dynamically.

## Python and NumPy in the guest

I ran two related checks on Donna, Chromium and Firefox. In each host the packaged Python 3.14.11 interpreter with `amy install numpy` (2.5.5) completed twelve threaded array reductions, giving 3,420. To measure live storage, a second executable embeds the packaged library with the same link dependencies as `demos/python/test/python-browser.mjs`. It uses the ordinary Python `threading` and NumPy APIs and takes an allocator census on the main thread after joining all children. It never replaces NumPy, the DSO loader, pthreads or the allocator. Each case uses a fresh guest process. There is one warm-up operation before the initial reading. Every job computes the sum of squares from zero through nine and the program checks the final answer.

| 256 measured jobs | 48 KiB blocks before → after, all three hosts | Additional bytes across all live blocks, Donna / Chromium / Firefox |
|---|---:|---:|
| Plain arithmetic, a new thread per job, NumPy absent | 0 → 0 | 208 / 208 / 208 |
| NumPy on the original thread | 1 → 1 | −48 / −48 / −48 |
| Plain arithmetic, new thread per job after importing NumPy | 2 → 258 | 12,583,120 / 12,583,120 / 12,583,120 |
| NumPy, new thread per job | 2 → 258 | 12,583,120 / 12,583,072 / 12,583,120 |
| NumPy, one new worker performs every job | 2 → 3 | 49,936 / 49,888 / 49,888 |

The bin count follows the number of fresh threads at **every** measured point. The program break stayed at 285,933,568 throughout each series. The synthetic library test attributes individual addresses. The Python trial counts blocks of the allocator's size for the real module, so attribution there relies on the controls. The 12 MiB result is the increase in this size class. The totals include other small changes. The worker case is one thread with a loop. A thread pool with a fixed bound is a practical way for an application author to achieve the same lifetime.

## Fix to prepare for a runtime batch

Make the lifetime explicit at the point where a host places a library's TLS. Both hosts should use the same typed guest allocation path. Distinguish TLS from the DSO's shared data, thread records and unrelated stack storage. Store the real aligned allocation base in a list owned by the thread. Establish ownership before initialization can fail. Account for the main thread, library loads initiated on a child, library synchronization, and an allocation failure after a previous library succeeded.

Keep the storage available through language and pthread destructors. Reclaim joined children only after a successful host wait. For detached ones, cover `__dolly_reap_detached` and the final thread's exit. A failed try-join and a timed out join leave the storage intact. A `dlclose` in another thread cannot by itself establish that every destructor has finished. Review `dso@0` and process-export compatibility together in the browser and Donna. Keep the current contract for existing programs until a compatible transition is chosen. A change to the compiler or libc belongs in the corresponding rebuild batch.

The conformance test should load two libraries with distinct alignments, mix joins and detaches, check the value in destructors, synchronize a library loaded after a thread has started and verify that the parent and a sibling still see their data when one ends. Arrange an observable reap after the detached case. Count live storage in a small guest test. A browser's process RSS is unsuitable as a pass condition. Keep the 1,024-thread and NumPy cases for targeted qualification. The smaller early census already distinguishes a retained block from a freed one.

## Reproducing the results

Use the same compiler and libc as the target image. I used the mimalloc header that matches Dolly's pinned 3.4.1 sources. Compile `tls-live.c` as `cc -O1 -pthread -rdynamic tls-live.c -o tls-loop`. Build `cc -O1 -shared -DSIZE=65536 tls-plugin.c -o lib65536.so` and repeat with 0 and 64 and matching names. Enable `threads` and `dso` and put the shared objects under `/workspace`. Run each mode in a separate process.

```sh
./tls-loop d 0 1024
./tls-loop d 65536 1024
./tls-loop r 65536 1024
./tls-loop f 65536 1024
./tls-loop k 65536 1024
./tls-loop d 64 1024
```

For the lifetime control, substitute `tls-check.c` for `tls-plugin.c` and link `tls-reclaim.c` with a private `test-client.c` as described above, with `extern void note_allocation(void *, size_t)` declared before the call. Compare modes `d` and `t` at 65,536. SHA-256 of my original census executable began `3a4e23b18765` and that of the special lifetime test `730d7fb1068f`. I verified all 21 synthetic result files against their expected live block counts and measured byte increments, including the zero and free controls.

For `np-live.c`, install NumPy, sqlite, bzip2, xz, zlib and curl from the same catalog. The assembler and linker must target Dolly. The measurement executable's hash was `3a4836f1d7a81372b8478991a224675bd760416b836d7f99692e27d5d651a7f1`. The test worked with a default runtime containing just the NumPy installation after compilation.

```sh
cc -O1 -pthread -rdynamic np-live.c -I/usr/include/python3.14 -o np-live \
    -lpython3.14 -lffi -llzma -lbz2 -lsqlite3 -lcurl \
    -L/usr/lib/python3.14/embed -lpyexpat -lHacl_HMAC -lHacl_Hash_BLAKE2 \
    -lHacl_Hash_MD5 -lHacl_Hash_SHA1 -lHacl_Hash_SHA2 -lHacl_Hash_SHA3 -lz -lm
for mode in a m p n w
do
    ./np-live "$mode" 256 || exit 1
done
```


### `tls-live.c`

```c
#define _GNU_SOURCE
#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <time.h>
#include "mimalloc.h"
#define REQUIRE(x) do { if(!(x)){fprintf(stderr,"FAIL line %d %s\n",__LINE__,#x);exit(1);} }while(0)
static uintptr_t (*call)(int);
static char mode;
static int block;
static uintptr_t previous[4096];
static long long ns(void) {
  struct timespec now;
  REQUIRE(!clock_gettime(CLOCK_MONOTONIC,&now));
  return (long long)now.tv_sec*1000000000 + now.tv_nsec;
}
static void *run(void *argument) {
  int i=(int)(uintptr_t)argument;
  int marker=(i % 254)+1;
  uintptr_t address=1;
  if(mode=='d')address=call(marker);
  if(mode=='k'||mode=='f'){
    void *p;
    if(posix_memalign(&p,16,(size_t)block)!=0)return NULL;
    address=(uintptr_t)p;
    volatile unsigned char *q=p;
    for(int k=0;k<block;k+=4096)q[k]=(unsigned char)marker;
    if(mode=='f')free(p);
  }
  previous[i]=address;
  return (void *)(uintptr_t)(address!=0);
}
struct census { size_t blocks, bytes, matched, storage; int count; };
static bool visit(const mi_heap_t *heap,const mi_heap_area_t *area,void *p,size_t n,void *arg) {
  (void)heap; (void)area;
  if(!p)return true;
  struct census *c=arg;
  ++c->blocks; c->bytes+=n;
  const uintptr_t base=(uintptr_t)p;
  for(int j=0;j<c->count;++j) {
    if(previous[j]>=base && previous[j]-base<n) {
      ++c->matched;
      c->storage+=n;
      break;
    }
  }
  return true;
}
static void sample(int count,long long start,int unique) {
  struct census c={.count=count};
  /* Every worker has been joined, so the test owns the heap while counting. */
  REQUIRE(mi_heap_visit_blocks(mi_heap_main(),true,visit,&c));
  printf("step\t%c\t%d\t%d\t%llu\t%d\t%lld\t%zu\t%zu\t%zu\t%zu\n",mode,block,count,(unsigned long long)(uintptr_t)sbrk(0),unique,ns()-start,c.blocks,c.bytes,c.matched,c.storage);
  REQUIRE(!fflush(stdout));
}
int main(int argc,char **argv) {
  REQUIRE(argc==4 && strlen(argv[1])==1 && strchr("ndfkr",argv[1][0]));
  mode=argv[1][0];block=atoi(argv[2]);int total=atoi(argv[3]);
  REQUIRE(total>=1 && total<=4096 && block>=0 && block<=65536);
  REQUIRE((size_t)total*block <= (192U<<20));
  void *library=NULL;
  if(mode=='d' || mode=='r'){
    char path[80];
    snprintf(path,sizeof path,"/workspace/lib%d.so",block);
    library=dlopen(path,RTLD_NOW);
    if(!library)fprintf(stderr,"dlopen: %s\n",dlerror());
    REQUIRE(library);
    call=(uintptr_t(*)(int))dlsym(library,"exercise");
    REQUIRE(call && call(255)!=0);
  }
  puts("phase\tmode\tbytes\tjoined\tbrk\tunique\tns\tlive\tbytesLive\tmatched\tallocated");
  int unique=0;
  long long start=ns();
  sample(0,start,unique);
  for(int i=0;i<total;i++){
    pthread_t id;void *ok=NULL;
    REQUIRE(!pthread_create(&id,NULL,run,(void *)(uintptr_t)i));
    REQUIRE(!pthread_join(id,&ok)&&ok);
    int seen=0;
    for(int k=0;k<i;k++)if(previous[i]==previous[k]){seen=1;break;}
    unique+=!seen;
    if(!((i+1)&i)||(i+1)%256==0 || i+1==total)sample(i+1,start,unique);
  }
  if(library)REQUIRE(!dlclose(library));
  printf("PASS\t%c\t%d\t%d\n",mode,block,total);
  return fflush(stdout)!=0;
}
```

### `tls-plugin.c`

```c
/* Compare the same plugin with and without thread-local storage. */
#include <stdint.h>
#if SIZE > 0
static _Thread_local volatile unsigned char storage[SIZE];
#endif
uintptr_t exercise(int marker) {
#if SIZE > 0
  for(int index=0;index<SIZE;index+=4096){
    if(storage[index]!=0)return 0;
    storage[index]=(unsigned char)marker;
  }
  return (uintptr_t)storage;
#else
  return marker!=0;
#endif
}
```

### `reclaim.diff`

```diff
--- tls-live.c
+++ tls-reclaim.c
@@ -13,6 +13,28 @@
 static char mode;
 static int block;
 static uintptr_t previous[4096];
+/* Proof of lifetime, one plugin and exactly one running thread in addition to
+ * the main thread. This test's wrapper forwards to the existing allocator. */
+static pthread_t parent;
+static pthread_key_t verify;
+static int checked;
+static uintptr_t base;
+static size_t length;
+void note_allocation(void *p,size_t size) {
+  uintptr_t address=(uintptr_t)p;
+  if(!pthread_equal(pthread_self(),parent)){
+    REQUIRE(!base && size>0 && address);
+    length=size;
+    base=address;
+  }
+}
+static void last_use(void *argument) {
+  size_t index=(size_t)argument-1;
+  REQUIRE(index<4096 && previous[index]!=0);
+  int marker=(int)(index%254)+1;
+  REQUIRE(call(-marker)==previous[index]);
+  checked++;
+}
 static long long ns(void) {
   struct timespec now;
   REQUIRE(!clock_gettime(CLOCK_MONOTONIC,&now));
@@ -22,7 +44,10 @@
   int i=(int)(uintptr_t)argument;
   int marker=(i % 254)+1;
   uintptr_t address=1;
-  if(mode=='d')address=call(marker);
+  if(mode=='d'||mode=='t'){
+    address=call(marker);
+    REQUIRE(!pthread_setspecific(verify,(void *)(uintptr_t)(i+1)));
+  }
   if(mode=='k'||mode=='f'){
     void *p;
     if(posix_memalign(&p,16,(size_t)block)!=0)return NULL;
@@ -58,12 +83,14 @@
   REQUIRE(!fflush(stdout));
 }
 int main(int argc,char **argv) {
-  REQUIRE(argc==4 && strlen(argv[1])==1 && strchr("ndfkr",argv[1][0]));
+  REQUIRE(argc==4 && strlen(argv[1])==1 && strchr("ndfkrt",argv[1][0]));
   mode=argv[1][0];block=atoi(argv[2]);int total=atoi(argv[3]);
   REQUIRE(total>=1 && total<=4096 && block>=0 && block<=65536);
   REQUIRE((size_t)total*block <= (192U<<20));
   void *library=NULL;
-  if(mode=='d' || mode=='r'){
+  parent=pthread_self();
+  REQUIRE(!pthread_key_create(&verify,last_use));
+  if(mode=='d' || mode=='r' || mode=='t'){
     char path[80];
     snprintf(path,sizeof path,"/workspace/lib%d.so",block);
     library=dlopen(path,RTLD_NOW);
@@ -80,12 +107,21 @@
     pthread_t id;void *ok=NULL;
     REQUIRE(!pthread_create(&id,NULL,run,(void *)(uintptr_t)i));
     REQUIRE(!pthread_join(id,&ok)&&ok);
+    if(mode=='d' || mode=='t'){
+      REQUIRE(checked==i+1);
+      if(block>0){
+        REQUIRE(base && previous[i]>=base && previous[i]-base<length);
+        if(mode=='t')free((void *)base);
+        base=0;
+      }
+    }
     int seen=0;
     for(int k=0;k<i;k++)if(previous[i]==previous[k]){seen=1;break;}
     unique+=!seen;
     if(!((i+1)&i)||(i+1)%256==0 || i+1==total)sample(i+1,start,unique);
   }
   if(library)REQUIRE(!dlclose(library));
+  REQUIRE(!pthread_key_delete(verify));
   printf("PASS\t%c\t%d\t%d\n",mode,block,total);
   return fflush(stdout)!=0;
 }
--- tls-plugin.c
+++ tls-check.c
@@ -5,6 +5,10 @@
 #endif
 uintptr_t exercise(int marker) {
 #if SIZE > 0
+  if(marker<0){
+    for(int index=0;index<SIZE;index+=4096)if(storage[index]!=(unsigned char)(-marker))return 0;
+    return (uintptr_t)storage;
+  }
   for(int index=0;index<SIZE;index+=4096){
     if(storage[index]!=0)return 0;
     storage[index]=(unsigned char)marker;
```

### `np-check.py`

```python
import sys,threading,time
import numpy as np
def compute():
    v=int((np.arange(10,dtype=np.int64)**2).sum())
    results.append(v)
print('PYTHON',sys.version.split()[0],np.__version__,flush=True)
results=[]
for i in range(12):
    t=threading.Thread(target=compute)
    t.start();t.join()
assert results==[285]*12
print('PASS',sum(results),flush=True)
```

### `np-live.c`

```c
/* Embed the Python package. Samples run in the parent between jobs. */
#define _GNU_SOURCE
#include <Python.h>
#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>
#include "mimalloc.h"
#define CHECK(x) do { if(!(x)){fprintf(stderr,"FAIL line %d %s\n",__LINE__,#x); exit(3);} }while(0)
struct count {size_t sz,blocks,bytes,same,near;};
static bool visit(const mi_heap_t *heap,const mi_heap_area_t *area,void *p,size_t n,void *arg){
 struct count *c=arg;
 if(!p)return true;
 c->blocks++;c->bytes+=n;
 if(n==c->sz)c->same++;
 if(n>=45112&&n<=65536)c->near++;
 return true;
}
static void sample(char mode,int n){
 struct count c={.sz=mi_good_size(45112)};
 CHECK(mi_heap_visit_blocks(mi_heap_main(),true,visit,&c));
 printf("%c\t%d\t%zu\t%zu\t%zu\t%zu\t%zu\t%llu\n",mode,n,c.sz,c.blocks,c.bytes,c.same,c.near,(unsigned long long)(uintptr_t)sbrk(0));
 CHECK(!fflush(stdout));
}
int main(int argc,char **argv){
 CHECK(argc==3 && strlen(argv[1])==1 && strchr("apnmsw",argv[1][0]));
 const char mode=*argv[1];const int max=atoi(argv[2]);
 CHECK(max>=1&&max<=2048);
 Py_Initialize();
 CHECK(PyRun_SimpleString("import threading, gc\nresult=0\n"
     "def arithmetic():\n global result\n result+=sum(i*i for i in range(10))\n"
     "def array():\n global result\n result+=int((np.arange(10,dtype=np.int64)**2).sum())\n"
     "def turn(fn):\n t=threading.Thread(target=fn)\n t.start()\n t.join()\n")==0);
 if(mode!='a')CHECK(PyRun_SimpleString("import numpy as np\narray()\nresult=0")==0);
 const char *cmd=(mode=='n'||mode=='w')?"turn(array)":mode=='m'?"array()":mode=='s'?"arithmetic()":"turn(arithmetic)";
 CHECK(PyRun_SimpleString(cmd)==0);
 CHECK(PyRun_SimpleString("assert result==285\nresult=0\ngc.collect()")==0);
 puts("mode\tjobs\tbin\tlive\tbytesLive\tbinCount\tnearCount\tbrk");
 sample(mode,0);
 if(mode=='w'){
   char script[160];
   snprintf(script,sizeof script,"def batch():\n for _ in range(%d):\n  array()\nturn(batch)\ngc.collect()",max);
   CHECK(PyRun_SimpleString(script)==0);
   sample(mode,max);
 }else for(int i=1;i<=max;i++){
   CHECK(PyRun_SimpleString(cmd)==0);
   if((i&(i-1))==0||i==max||i%128==0){
     CHECK(PyRun_SimpleString("gc.collect()")==0);
     sample(mode,i);
   }
 }
 char line[80];
 snprintf(line,sizeof line,"assert result==%d, result",285*max);
 CHECK(PyRun_SimpleString(line)==0);
 CHECK(!Py_FinalizeEx());
 printf("PASS\t%c\t%d\n",mode,max);
 return 0;
}
```
