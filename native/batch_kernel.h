/* CPU-only multi-step cell path. The original one-step CPU/CUDA path stays
 * untouched. Each step keeps particle order, expires then injects, runs the
 * same advance_one(), and returns sparse events in that same order. */
#define BATCH_HEADER 16
#define BATCH_PARTICLE_STRIDE (SHIELD_PARTICLE_STRIDE + 2)
#define BATCH_EVENT_STRIDE (BATCH_PARTICLE_STRIDE + 1)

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
  for(int i=0;i<n;i++){
   double *p=state+(size_t)i*BATCH_PARTICLE_STRIDE;
   advance_one(c,sources,p);
   int code=(int)p[15];
   if(code>1){error=code;break;}
   if(p[22]>max_gyro)max_gyro=p[22];
   if(code||p[17]||p[38]||p[20]||p[29]||p[33]||p[35]>0){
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
