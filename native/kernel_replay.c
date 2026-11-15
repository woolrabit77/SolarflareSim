/* Standalone bit-exact replay of captured advance_many calls (no Godot).
 *   kernel_replay [--stats] [--threads N] [--bench N] <fixture_dir>...
 * --stats keeps going after a mismatch and reports how many values differ and the
 * largest relative difference (for experiments that may change last bits).
 * Each fixture dir holds call%03d_{constants,sources,input,output}.f64 written
 * by scripts/physics/native_accelerator.gd (tools/capture_kernel_fixtures.gd).
 * The zero-filled tail of the event region is not stored and is restored here.
 * Exit code is non-zero on any mismatch. Built by tools/test-kernel.py. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <windows.h>
#include "kernel_model.h"
#include "batch_kernel.h"

typedef struct {double *data;size_t count;} Array;

static int load(const char *dir,int call,const char *name,Array *out){
 char path[1024];snprintf(path,sizeof(path),"%s/call%03d_%s.f64",dir,call,name);
 FILE *f=fopen(path,"rb");if(!f)return 0;
 fseek(f,0,SEEK_END);long bytes=ftell(f);fseek(f,0,SEEK_SET);
 out->count=(size_t)bytes/sizeof(double);out->data=malloc(bytes>0?(size_t)bytes:8);
 if(!out->data||fread(out->data,1,(size_t)bytes,f)!=(size_t)bytes){fclose(f);return -1;}
 fclose(f);return 1;
}
static double now_s(void){LARGE_INTEGER f,t;QueryPerformanceFrequency(&f);QueryPerformanceCounter(&t);return (double)t.QuadPart/(double)f.QuadPart;}

typedef struct {Array constants,sources,input,output;size_t full;} Call;

int main(int argc,char **argv){
 int bench=0,ai=1,failures=0,checked=0,stats=0;
 for(;ai<argc;){
  if(strcmp(argv[ai],"--stats")==0){stats=1;ai++;}
  else if(strcmp(argv[ai],"--threads")==0&&ai+1<argc){batch_set_threads(atoi(argv[ai+1]));ai+=2;}
  else if(strcmp(argv[ai],"--bench")==0&&ai+1<argc){bench=atoi(argv[ai+1]);ai+=2;}
  else break;
 }
 if(ai>=argc){fprintf(stderr,"usage: kernel_replay [--stats] [--threads N] [--bench N] <fixture_dir>...\n");return 2;}
 for(;ai<argc;ai++){
  const char *dir=argv[ai];Call *calls=NULL;int n=0;
  for(;;){
   Call call={0};int ok=load(dir,n,"constants",&call.constants);
   if(ok==0)break;
   if(ok<0||load(dir,n,"sources",&call.sources)<=0||load(dir,n,"input",&call.input)<=0||load(dir,n,"output",&call.output)<=0){fprintf(stderr,"%s: cannot read call %d\n",dir,n);return 2;}
   if(call.constants.count!=SHIELD_CONSTANTS||call.input.count<BATCH_HEADER){fprintf(stderr,"%s: call %d malformed\n",dir,n);return 2;}
   const double *h=call.input.data;
   call.full=(size_t)BATCH_HEADER+(size_t)h[0]+(size_t)h[3]*BATCH_PARTICLE_STRIDE+(size_t)h[2]*BATCH_EVENT_STRIDE+(size_t)h[4]*BATCH_EVENT_STRIDE;
   if(call.input.count>call.full||call.output.count>call.full){fprintf(stderr,"%s: call %d larger than header allows\n",dir,n);return 2;}
   calls=realloc(calls,sizeof(Call)*(size_t)(n+1));calls[n++]=call;
  }
  if(n==0){fprintf(stderr,"%s: no calls found\n",dir);failures++;continue;}
  double *work=NULL,*expected=NULL;size_t cap=0;
  int fixture_bad=0;double steps=0,max_rel=0;size_t differing=0,total=0;
  for(int k=0;k<n;k++){
   Call *c=&calls[k];
   if(c->full>cap){cap=c->full;work=realloc(work,cap*sizeof(double));expected=realloc(expected,cap*sizeof(double));}
   memset(work,0,c->full*sizeof(double));memcpy(work,c->input.data,c->input.count*sizeof(double));
   memset(expected,0,c->full*sizeof(double));memcpy(expected,c->output.data,c->output.count*sizeof(double));
   advance_many(c->constants.data,c->sources.count?c->sources.data:NULL,work);
   steps+=work[10];checked++;
   for(size_t i=0;i<c->full;i++){
    total++;
    if(memcmp(&work[i],&expected[i],sizeof(double))!=0){
     if(!stats){
      printf("MISMATCH %s call %d index %zu: got %.17g (0x%016llx) expected %.17g (0x%016llx)\n",dir,k,i,work[i],(unsigned long long)*(uint64_t*)&work[i],expected[i],(unsigned long long)*(uint64_t*)&expected[i]);
      fixture_bad=1;break;
     }
     differing++;fixture_bad=1;
     double d=fabs(work[i]-expected[i]),m=fabs(expected[i]),rel=m>0?d/m:d;
     if(rel>max_rel)max_rel=rel;
    }
   }
   if(fixture_bad&&!stats)break;
  }
  if(stats)printf("STATS %s: %zu of %zu values differ, max relative difference %.3g\n",dir,differing,total,max_rel);
  if(fixture_bad)failures++;else printf("OK %s: %d calls, %.0f particle-steps bit-identical\n",dir,n,steps);
  if(bench>0&&(!fixture_bad||stats)){
   double total=0;
   for(int r=0;r<bench;r++)for(int k=0;k<n;k++){
    Call *c=&calls[k];
    memset(work,0,c->full*sizeof(double));memcpy(work,c->input.data,c->input.count*sizeof(double));
    double t0=now_s();advance_many(c->constants.data,c->sources.count?c->sources.data:NULL,work);total+=now_s()-t0;
   }
   printf("BENCH %s: %d reps, %.4f s total, %.1f ns/particle-step\n",dir,bench,total,total*1e9/(steps*bench));
  }
 }
 if(failures){printf("FAILED: %d fixture(s) differ\n",failures);return 1;}
 printf("PASSED: %d calls bit-identical\n",checked);return 0;
}
