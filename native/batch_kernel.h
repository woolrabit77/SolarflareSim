/* CPU-only multi-step cell path. The original one-step CPU/CUDA path stays
 * untouched. Each step keeps particle order, expires then injects, runs the
 * same advance_one(), and returns sparse events in that same order. */
#define BATCH_HEADER 16
#define BATCH_PARTICLE_STRIDE (SHIELD_PARTICLE_STRIDE + 2)
#define BATCH_EVENT_STRIDE (BATCH_PARTICLE_STRIDE + 1)

/* ---- Optional worker pool for the per-particle loop (CPU build only) ----
 * Particles within one macro step are independent: advance_one() reads the shared
 * constants/sources and writes only its own particle slot. The pool only runs that
 * pure loop; everything order dependent (error detection, events, compaction) stays
 * serial in advance_many, so the output is bit-identical for any thread count.
 * Concurrency: one process-wide pool serves one job at a time. A caller takes it with
 * a try-lock (busy flag); a caller that finds it busy simply runs its step serially,
 * so simultaneous Godot threads never wait on each other and never share job state.
 * The caller thread works too (threads = workers + 1), chunks are handed out through
 * an atomic index (particle cost varies by orders of magnitude). Not part of CUDA. */
#if defined(_WIN32) && !defined(__CUDACC__)
#define BATCH_POOL 1
#include <windows.h>
#include <stdlib.h>
#define BATCH_MAX_THREADS 64
#define BATCH_PARALLEL_MIN 32 /* smaller steps do not repay waking the workers */
typedef struct {const double *c,*sources;double *state;int n,chunk,wakes,stride;volatile LONG next,finished;} BatchJob;
static BatchJob batch_job;
static HANDLE batch_workers[BATCH_MAX_THREADS],batch_wake,batch_done;
static int batch_worker_n=0,batch_threads=0; /* batch_threads: 0 = not decided yet */
static volatile LONG batch_busy=0,batch_quit=0;
static void batch_run_chunks(BatchJob *j){
 for(;;){
  int start=(int)InterlockedExchangeAdd(&j->next,j->chunk);
  if(start>=j->n)break;
  int end=start+j->chunk;if(end>j->n)end=j->n;
  for(int i=start;i<end;i++)advance_one(j->c,j->sources,j->state+(size_t)i*j->stride);
 }
}
static DWORD WINAPI batch_worker(LPVOID arg){
 (void)arg;
 for(;;){
  WaitForSingleObject(batch_wake,INFINITE);
  if(batch_quit)break;
  batch_run_chunks(&batch_job);
  if(InterlockedIncrement(&batch_job.finished)==batch_job.wakes)SetEvent(batch_done);
 }
 return 0;
}
/* Thread count: SOLAR_WIND_THREADS (read once) or logical CPUs - 1, capped at 8. */
static int batch_default_threads(void){
 const char *env=getenv("SOLAR_WIND_THREADS");
 int t;
 if(env&&*env)t=atoi(env);
 else{SYSTEM_INFO si;GetSystemInfo(&si);t=(int)si.dwNumberOfProcessors-1;if(t>8)t=8;}
 return t<1?1:(t>BATCH_MAX_THREADS?BATCH_MAX_THREADS:t);
}
/* Join and release the workers. Only call when no advance_many is running. */
static void batch_pool_shutdown(void){
 if(batch_worker_n>0){
  batch_quit=1;ReleaseSemaphore(batch_wake,batch_worker_n,NULL);
  WaitForMultipleObjects((DWORD)batch_worker_n,batch_workers,TRUE,INFINITE);
  for(int i=0;i<batch_worker_n;i++)CloseHandle(batch_workers[i]);
 }
 if(batch_wake)CloseHandle(batch_wake);
 if(batch_done)CloseHandle(batch_done);
 batch_wake=batch_done=NULL;batch_worker_n=0;batch_quit=0;
}
/* Test hook (kernel_replay --threads N): total threads including the caller. */
static void batch_set_threads(int t){
 while(InterlockedCompareExchange(&batch_busy,1,0)!=0)Sleep(1);
 batch_pool_shutdown();
 batch_threads=t<1?1:(t>BATCH_MAX_THREADS?BATCH_MAX_THREADS:t);
 InterlockedExchange(&batch_busy,0);
}
/* Advances all n particles of one step. Returns 0 (nothing done) when the step is
 * too small, a single thread is configured or the pool is serving another caller. */
/* stride: doubles per particle slot (the one-step and multi-step paths differ). */
static int batch_parallel_stride(const double *c,const double *sources,double *state,int n,int stride){
 if(n<BATCH_PARALLEL_MIN||InterlockedCompareExchange(&batch_busy,1,0)!=0)return 0;
 if(batch_threads==0)batch_threads=batch_default_threads();
 int ok=0;
 if(batch_threads>1&&batch_worker_n==0){
  batch_wake=CreateSemaphoreA(NULL,0,BATCH_MAX_THREADS,NULL);batch_done=CreateEventA(NULL,FALSE,FALSE,NULL);
  if(batch_wake&&batch_done){
   batch_quit=0;
   for(int i=0;i<batch_threads-1;i++){HANDLE h=CreateThread(NULL,0,batch_worker,NULL,0,NULL);if(!h)break;batch_workers[batch_worker_n++]=h;}
  }
  if(batch_worker_n==0)batch_pool_shutdown();
 }
 if(batch_worker_n>0){
  int chunk=n/(batch_threads*32);if(chunk<1)chunk=1;if(chunk>8)chunk=8;
  int chunks=(n+chunk-1)/chunk,wakes=chunks-1<batch_worker_n?chunks-1:batch_worker_n;
  BatchJob *j=&batch_job;
  j->c=c;j->sources=sources;j->state=state;j->n=n;j->chunk=chunk;j->wakes=wakes;j->stride=stride;j->next=0;j->finished=0;
  ReleaseSemaphore(batch_wake,wakes,NULL);
  batch_run_chunks(j);
  WaitForSingleObject(batch_done,INFINITE); /* all woken workers have finished with the job */
  ok=1;
 }
 InterlockedExchange(&batch_busy,0);
 return ok;
}
#else
static int batch_parallel_stride(const double *c,const double *sources,double *state,int n,int stride){(void)c;(void)sources;(void)state;(void)n;(void)stride;return 0;}
static void batch_pool_shutdown(void){}
static void batch_set_threads(int t){(void)t;}
#endif

static int batch_parallel_advance(const double *c,const double *sources,double *state,int n){return batch_parallel_stride(c,sources,state,n,BATCH_PARTICLE_STRIDE);}
static void advance_many(const double *constants,const double *sources,double *buffer){
 int steps=(int)buffer[0],n=(int)buffer[1],inject_n=(int)buffer[2],capacity=(int)buffer[3],event_capacity=(int)buffer[4];
 double *attempts=buffer+BATCH_HEADER;
 double *state=attempts+steps;
 double *injections=state+(size_t)capacity*BATCH_PARTICLE_STRIDE;
 double *events=injections+(size_t)inject_n*BATCH_EVENT_STRIDE;
 double c[SHIELD_CONSTANTS];memcpy(c,constants,sizeof(c));
 double t=c[41],lifetime=3.0*(c[39]-c[38])/c[5],max_gyro=0;
 int inject_at=0,event_n=0,expired=0,emitted=0,error=0;double work=0;
 for(int k=0;k<steps;k++){
  int keep=0;
  for(int i=0;i<n;i++){
   double *p=state+(size_t)i*BATCH_PARTICLE_STRIDE;
   if(t-p[SHIELD_PARTICLE_STRIDE]>=lifetime){expired++;continue;}
   if(keep!=i)memmove(state+(size_t)keep*BATCH_PARTICLE_STRIDE,p,BATCH_PARTICLE_STRIDE*sizeof(double));
   keep++;
  }
  n=keep;
  if(n+(int)attempts[k]>10000){error=102;break;}
  while(inject_at<inject_n&&(int)injections[(size_t)inject_at*BATCH_EVENT_STRIDE]==k){
   if(n>=capacity){error=103;break;}
   memcpy(state+(size_t)n*BATCH_PARTICLE_STRIDE,injections+(size_t)inject_at*BATCH_EVENT_STRIDE+1,BATCH_PARTICLE_STRIDE*sizeof(double));
   n++;inject_at++;emitted++;
  }
  if(error)break;
  work+=n;c[41]=t;c[48]=n;keep=0;
  /* Parallel step: all particles advance first, then the serial scan below handles
   * errors/events/compaction in particle order exactly as before. */
  int advanced=batch_parallel_advance(c,sources,state,n);
  for(int i=0;i<n;i++){
   double *p=state+(size_t)i*BATCH_PARTICLE_STRIDE;
   if(!advanced)advance_one(c,sources,p);
   int code=(int)p[15];
   /* Codes 1..3 (substep budget, step underflow, validity limit) concern one
    * particle: it is retired as an event. This path only runs with the
    * "retire" policy, so one such particle never stops the whole run. */
   if(code>3){error=code;break;}
   if(p[22]>max_gyro)max_gyro=p[22];
   if(code||p[17]||p[38]||p[20]){
    if(event_n>=event_capacity){error=101;break;}
    double *e=events+(size_t)event_n*BATCH_EVENT_STRIDE;e[0]=t;
    memcpy(e+1,p,BATCH_PARTICLE_STRIDE*sizeof(double));event_n++;
   }
   if(!code&&p[16]){
    if(keep!=i)memmove(state+(size_t)keep*BATCH_PARTICLE_STRIDE,p,BATCH_PARTICLE_STRIDE*sizeof(double));
    keep++;
   }
  }
  if(error)break;
  n=keep;t+=c[42];
 }
 buffer[5]=error;buffer[6]=event_n;buffer[7]=n;buffer[8]=expired;buffer[9]=emitted;buffer[10]=work;buffer[11]=max_gyro;buffer[12]=t;
}
