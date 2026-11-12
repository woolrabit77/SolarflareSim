/* Same prescribed-field Float64 Boris model as particle_engine.gd.
 * No fast-math, reduced gyro limit, absorption bypass or artificial shielding.
 * Used unchanged by the compiled CPU reference and NVRTC CUDA kernel. */
#ifndef __CUDACC__
#include <math.h>
#define F static inline
#else
#define F __device__ __forceinline__
#endif
#define SHIELD_CONSTANTS 302
#define SHIELD_PARTICLE_STRIDE 39
#define SHIELD_IMAGE_COUNT 17
#define SHIELD_IMAGE_POSITIONS 60
#define SHIELD_PLANET_IMAGES_QUIET 94
#define SHIELD_PLANET_IMAGES_STORM 145
#define SHIELD_SATELLITE_IMAGES_QUIET 196
#define SHIELD_SATELLITE_IMAGES_STORM 247
#define SHIELD_PRESSURE_PROBE_ENABLED 298
#define SHIELD_PRESSURE_PROBE_X 299
#define SHIELD_PRESSURE_PROBE_HALFHEIGHT 300
#define SHIELD_SATELLITE_ABSORBING 301
typedef struct {double x,y,z;} V;
F V v3(double x,double y,double z){V v={x,y,z};return v;}
F V add(V a,V b){return v3(a.x+b.x,a.y+b.y,a.z+b.z);}
F V mul(V a,double b){return v3(a.x*b,a.y*b,a.z*b);}
F double dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
F double norm(V a){return sqrt(dot(a,a));}
F V cross(V a,V b){return v3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x);}
/* KERNEL_FAST_POW (default off) swaps pow(x,3) for multiplications; this can change last bits. */
#ifdef KERNEL_FAST_POW
F double pw3(double x){return x*x*x;}
#else
F double pw3(double x){return pow(x,3);}
#endif
F double mn(double a,double b){return a<b?a:b;}
F double mx(double a,double b){return a>b?a:b;}
F double clampd(double a,double b,double c){return mn(mx(a,b),c);}
F V axis(double degrees,double elevation){double a=degrees*0.017453292519943295,e=elevation*0.017453292519943295;return v3(cos(a)*cos(e),sin(a)*cos(e),sin(e));}
F V dipole(V r,V m,double radius){double d=norm(r),mu=1.25663706212e-6/(4*3.14159265358979323846);if(d<radius)return mul(m,2*mu/pw3(radius));V n=mul(r,1/mx(d,1e-30));return mul(add(mul(n,3*dot(m,n)),mul(m,-1)),mu/pw3(d));}
F V satpos(const double*c,double t){if(c[22]==1)return v3(-1.5e9,0,0);if(c[22]==2){double r=42164000.0,w=sqrt(6.67430e-11*c[24]/pw3(r));return mul(axis(c[23]+w*t*57.29577951308232,0),r);}return v3(-c[20],c[21],0);}
/* Time-independent model values, computed once per advance_one call. */
typedef struct {V planet_m,sat_a,sat_m,sat_o,imf_quiet,imf_storm,wind_u;V src_m[32];} ModelPrep;
F void prep_make(const double*c,const double*s,ModelPrep*pr){
 pr->planet_m=mul(axis(c[2],c[3]),c[1]*pw3(c[0])*12.56637061435917295384/1.25663706212e-6);
 pr->sat_a=axis(c[16],c[17]);pr->sat_m=mul(pr->sat_a,c[15]);pr->sat_o=mul(pr->sat_a,c[18]*1.5);
 pr->imf_quiet=axis(c[10],c[11]);pr->imf_storm=axis(c[37],c[11]);pr->wind_u=axis(c[12],0);
 if(c[25]==3){int n=(int)c[49];if(n>32)n=32;for(int i=0;i<n;i++){const double*q=s+i*6;pr->src_m[i]=mul(axis(q[4],q[5]),q[3]);}}
}
/* Values that depend only on the evaluation time, computed once per time. */
typedef struct {double t,rp,rs;V sat;int nested;} TimeState;
F double shield_radius(const double*c,double t,double origin,int slot);
F int shield_nested(const double*c,V sat,double rp,double rs);
F TimeState ts_make(const double*c,double t){
 TimeState ts;ts.t=t;ts.sat=v3(0,0,0);ts.rp=0;ts.rs=0;ts.nested=0;
 if(c[27]||c[50]||c[58])ts.sat=satpos(c,t);
 if(c[50]||c[58]){ts.rp=shield_radius(c,t,0,51);ts.rs=shield_radius(c,t,ts.sat.x,54);}
 if(c[50])ts.nested=shield_nested(c,ts.sat,ts.rp,ts.rs);
 return ts;
}
F V satellite(const double*c,const double*s,const ModelPrep*pr,V p,V sat){
 if(!c[27]||!c[28])return v3(0,0,0);
 V r=add(p,mul(sat,-1)),a=pr->sat_a,m=pr->sat_m;
 if(c[25]==0)return dipole(r,m,c[18]);
 if(c[25]==2){V o=pr->sat_o;return add(dipole(add(r,o),m,c[18]*0.5),dipole(add(r,mul(o,-1)),mul(m,-1),c[18]*0.5));}
 if(c[25]==1){double axial=dot(r,a);V radial=add(r,mul(a,-axial));double rho=norm(radial);if(rho<1e-20||pow(rho-c[18],2)+axial*axial>pow(c[18]*0.25,2))return v3(0,0,0);return mul(cross(a,radial),1.25663706212e-6*c[19]/(6.28318530717958647692*rho*rho));}
 V result=v3(0,0,0);for(int i=0;i<(int)c[49];i++){const double*q=s+i*6;result=add(result,dipole(add(r,v3(-q[0],-q[1],0)),pr->src_m[i],q[2]));}return result;
}
F void wind(const double*c,const ModelPrep*pr,double t,double x,V*b,V*e){
 double travel=c[29]?mx(c[4]*149597870700.0+x-695700000.0,0)/c[33]:(x-c[38])/c[33];
 int storm=c[30]&&t>=c[31]+travel&&t<c[31]+travel+c[32];
 int present=!c[29]||t>=mx(c[4]*149597870700.0+x-695700000.0,0)/c[5]||storm;
 if(!present){*b=v3(0,0,0);*e=v3(0,0,0);return;}
 V imf=mul(storm?pr->imf_storm:pr->imf_quiet,c[9]*(storm?c[35]:1));
 *b=v3(imf.x/(c[4]*c[4]),imf.y/c[4],imf.z/c[4]);
 V u=mul(pr->wind_u,storm?c[33]:c[5]);*e=mul(cross(u,*b),-1);
}
F double shield_radius(const double*c,double t,double origin,int slot){
 double sx=origin-(isfinite(c[slot+1])?c[slot+1]:0),travel=c[29]?mx(c[4]*149597870700.0+sx-695700000.0,0)/c[33]:(sx-c[38])/c[33];
 if(c[30]&&t>=c[31]+travel&&t<c[31]+travel+c[32])return c[slot+1];
 double qx=origin-(isfinite(c[slot])?c[slot]:0);
 return !c[29]||t>=mx(c[4]*149597870700.0+qx-695700000.0,0)/c[5]?c[slot]:c[slot+2];
}
F double shield_boundary(const double*c,V p,double r0,double offset){
 if(r0<=0)return 0;if(!isfinite(r0))return r0;
 double r=sqrt(p.x*p.x+p.y*p.y),cosine=-p.x/mx(r,1e-30);
 return r0*pow(2/mx(1+cosine,1e-12),c[57])+offset;
}
F int shield_contains(const double*c,V p,double r0){return r0>0&&isfinite(r0)&&sqrt(p.x*p.x+p.y*p.y)<=shield_boundary(c,p,r0,0);}
/* Same test, also returning the boundary radius so shield_distance can reuse it. */
F int shield_contains_b(const double*c,V p,double r0,double*boundary){
 if(!(r0>0&&isfinite(r0)))return 0;
 double bd=shield_boundary(c,p,r0,0);*boundary=bd;return sqrt(p.x*p.x+p.y*p.y)<=bd;
}
/* Result of one field evaluation: wind electric field, inside-shield flag and cached boundary radii (-1 = not computed; real radii are positive). */
typedef struct {V e;int inside;double bp,bs;} MagOut;
F int shield_nested(const double*c,V sat,double rp,double rs){return c[26]&&isfinite(rp)&&isfinite(rs)&&rs>0&&shield_contains(c,add(sat,v3(-rs,0,0)),rp);}
F V shield_curved_images(const double*c,V p,V center,double r0,int slot){
 V result=v3(0,0,0);
 for(int i=0;i<SHIELD_IMAGE_COUNT;i++){
  V image=add(center,v3(r0*c[SHIELD_IMAGE_POSITIONS+2*i],r0*c[SHIELD_IMAGE_POSITIONS+2*i+1],0));
  V moment=v3(c[slot+3*i],c[slot+3*i+1],c[slot+3*i+2]);
  result=add(result,dipole(add(p,mul(image,-1)),moment,1));
 }
 return result;
}
F V confined_magnetic(const double*c,const double*s,const ModelPrep*pr,V p,const TimeState*ts,MagOut*o){
 V sat=ts->sat,local=add(p,mul(sat,-1)),bp=v3(0,0,0),bs=v3(0,0,0),b;
 double rp=ts->rp,rs=ts->rs;
 o->bp=-1.0;o->bs=-1.0;
 int ip=c[26]&&shield_contains_b(c,p,rp,&o->bp),nested=ts->nested,is=c[27]&&c[28]&&!nested&&shield_contains_b(c,local,rs,&o->bs);
 if(c[26]){V m=pr->planet_m;if(ip)bp=add(dipole(p,m,c[0]),shield_curved_images(c,p,v3(0,0,0),rp,rp==c[52]?SHIELD_PLANET_IMAGES_STORM:SHIELD_PLANET_IMAGES_QUIET));else if(!isfinite(rp))bp=dipole(p,m,c[0]);}
 if(c[27]&&c[28]){if(c[25]==1)bs=satellite(c,s,pr,p,sat);else if(nested){if(ip)bs=satellite(c,s,pr,p,sat);}else if(is)bs=add(satellite(c,s,pr,p,sat),shield_curved_images(c,p,sat,rs,rs==c[55]?SHIELD_SATELLITE_IMAGES_STORM:SHIELD_SATELLITE_IMAGES_QUIET));else if(!isfinite(rs))bs=satellite(c,s,pr,p,sat);}
 wind(c,pr,ts->t,p.x,&b,&o->e);o->inside=ip||is;return add(add(bp,bs),ip||is?v3(0,0,0):b);
}
F double shield_distance(const double*c,V p,double r0,double boundary){
 if(r0<=0||!isfinite(r0))return 1e300;
 double r=sqrt(p.x*p.x+p.y*p.y),cosine=-p.x/mx(r,1e-30),slope=c[57]*p.y/mx(r*(1+cosine),1e-12);
 if(!(boundary>=0))boundary=shield_boundary(c,p,r0,0);
 return mx(fabs(r-boundary)/sqrt(1+slope*slope),1e-6*r0);
}
F double shield_length(const double*c,V p,const TimeState*ts,const MagOut*o){
 double limit=shield_distance(c,p,ts->rp,o->bp);
 if(c[27]&&c[28]&&!ts->nested)limit=mn(limit,shield_distance(c,add(p,mul(ts->sat,-1)),ts->rs,o->bs));return limit;
}
F double exposure_value_r(const double*c,V p,double r0){return r0>0&&isfinite(r0)?sqrt(p.x*p.x+p.y*p.y)-shield_boundary(c,p,r0,c[59]):1e300;}
F double exposure_value(const double*c,V p,double t){return exposure_value_r(c,p,shield_radius(c,t,0,51));}
F double exposure_crossing(const double*c,V a,V b,double t,double h,double r0a){
 if(exposure_value_r(c,a,r0a)<=0||exposure_value(c,b,t+h)>0)return 2;
 double lo=0,hi=1;V delta=add(b,mul(a,-1));for(int i=0;i<32;i++){double mid=(lo+hi)*0.5;if(exposure_value(c,add(a,mul(delta,mid)),t+h*mid)>0)lo=mid;else hi=mid;}double f=(lo+hi)*0.5;return a.x+f*(b.x-a.x)<0?f:2;
}
F double boundary_value_r(const double*c,V p,double r0){return r0>0&&isfinite(r0)?sqrt(p.x*p.x+p.y*p.y)-shield_boundary(c,p,r0,0):1e300;}
F double boundary_value(const double*c,V p,double t){return boundary_value_r(c,p,shield_radius(c,t,0,51));}
F double boundary_crossing(const double*c,V a,V b,double t,double h,double r0a){
 if(boundary_value_r(c,a,r0a)<=0||boundary_value(c,b,t+h)>0)return 2;
 double lo=0,hi=1;V delta=add(b,mul(a,-1));for(int i=0;i<32;i++){double mid=(lo+hi)*0.5;if(boundary_value(c,add(a,mul(delta,mid)),t+h*mid)>0)lo=mid;else hi=mid;}return (lo+hi)*0.5;
}
F V boundary_normal(const double*c,V p){double r=mx(sqrt(p.x*p.x+p.y*p.y),1e-30),co=-p.x/r,si=p.y/r,slope=c[57]*si/mx(1+co,1e-12);V n=v3(-co-slope*si,si-slope*co,0);return mul(n,1/mx(norm(n),1e-30));}
F V magnetic(const double*c,const double*s,const ModelPrep*pr,V p,const TimeState*ts,MagOut*o){
 if(c[50])return confined_magnetic(c,s,pr,p,ts,o);
 V b;o->inside=0;o->bp=-1.0;o->bs=-1.0;wind(c,pr,ts->t,p.x,&b,&o->e);
 if(c[26])b=add(b,dipole(p,pr->planet_m,c[0]));
 return add(b,satellite(c,s,pr,p,ts->sat));
}
F V boris(V v,V e,V b,double qm,double h){V he=mul(e,qm*h*0.5),vm=add(v,he),t=mul(b,qm*h*0.5),s=mul(t,2/(1+dot(t,t))),vp=add(vm,cross(vm,t));return add(add(vm,cross(vp,s)),he);}
F void advance_one(const double*c,const double*s,double*p){
 V pos=v3(p[0],p[1],p[2]),vel=v3(p[3],p[4],p[5]),initial=v3(p[6],p[7],p[8]);
 double dt=c[42],remaining=dt,elapsed=0,qm=p[10]/p[9],angle=0,number=0,energy=0,deflection=0;
 int steps=0,count=0,hit=0,sat_hit=0,measured=(int)p[13],error=0;
 ModelPrep pr;prep_make(c,s,&pr);
 p[29]=0;p[33]=0;p[35]=0;p[36]=0;p[37]=0;
 int artificial=c[28]&&c[27]&&((c[25]==0||c[25]==2)?c[15]!=0:c[25]==1?c[19]!=0:0);
 if(c[28]&&c[27]&&c[25]==3)for(int i=0;i<(int)c[49];i++)artificial=artificial||s[i*6+3]!=0;
 while(remaining>dt*1e-12){
  if(steps>=(int)c[44]){error=1;break;}
  double now=c[41]+elapsed;TimeState tn=ts_make(c,now);MagOut mo;V b=magnetic(c,s,&pr,pos,&tn,&mo);
  double gyro=fabs(qm)*norm(b),scale=mx(norm(pos),c[0]);
  if(artificial){V sr=add(pos,mul(tn.sat,-1));scale=mn(scale,mx(norm(sr),c[18]*0.25));if(c[25]==3)for(int i=0;i<(int)c[49];i++){const double*q=s+i*6;scale=mn(scale,mx(norm(add(sr,v3(-q[0],-q[1],0))),q[2]));}}
  double h=mn(remaining,c[43]/mx(gyro,1e-30));h=mn(h,0.08*scale/mx(norm(vel),1));
  if(c[50])h=mn(h,0.08*shield_length(c,pos,&tn,&mo)/mx(norm(vel),1));
  V midpoint=v3(0,0,0),wm,bm;
  for(int retry=0;retry<12;retry++){
   midpoint=add(pos,mul(vel,h*0.5));midpoint.z=0;
   TimeState tmid=ts_make(c,now+h*0.5);MagOut mm;bm=magnetic(c,s,&pr,midpoint,&tmid,&mm);wm=mm.e;if(c[50]&&mm.inside)wm=v3(0,0,0);
   double midgyro=fabs(qm)*norm(bm);if(midgyro*h<=c[43]*1.001)break;h=mn(h*0.5,c[43]/mx(midgyro,1e-30));
  }
  if(h<1e-16||!isfinite(h)){error=2;break;}
  V old=pos,nv=boris(vel,wm,bm,qm,h),np=add(midpoint,mul(nv,h*0.5));np.z=0;
  if(!isfinite(norm(nv))||norm(nv)>0.1*299792458.0){error=3;break;}
  angle=mx(angle,fabs(qm)*norm(bm)*h);
  double dx=np.x-old.x,dy=np.y-old.y,denom=dx*dx+dy*dy;
  /* A segment entirely to one side of the largest relevant circle cannot
   * hit it. Skip the square root only when that conclusion is exact. */
  double check_radius=(c[50]&&c[26])?1.5*c[0]:c[0],minimum=1e300,fraction=2;
  if(!((old.x>check_radius&&np.x>check_radius)||(old.x< -check_radius&&np.x< -check_radius)||(old.y>check_radius&&np.y>check_radius)||(old.y< -check_radius&&np.y< -check_radius))){
   double nearest=clampd(-(old.x*dx+old.y*dy)/mx(denom,1e-30),0,1);
   minimum=sqrt(pow(old.x+nearest*dx,2)+pow(old.y+nearest*dy,2));
  }
  if(minimum<=c[0]){double qb=2*(old.x*dx+old.y*dy),qc=pow(norm(old),2)-c[0]*c[0];fraction=clampd((-qb-sqrt(mx(qb*qb-4*denom*qc,0)))/mx(2*denom,1e-30),0,1);}
  double planet_fraction=fraction,satellite_fraction=2;
  if(c[27]&&c[SHIELD_SATELLITE_ABSORBING]){
   V a=add(old,mul(tn.sat,-1)),b=add(np,mul(satpos(c,now+h),-1)),d=add(b,mul(a,-1));
   if(!((a.x>c[18]&&b.x>c[18])||(a.x< -c[18]&&b.x< -c[18])||(a.y>c[18]&&b.y>c[18])||(a.y< -c[18]&&b.y< -c[18]))){
    double dd=d.x*d.x+d.y*d.y,nearest_fraction=clampd(-(a.x*d.x+a.y*d.y)/mx(dd,1e-30),0,1);
    double closest=sqrt(pow(a.x+nearest_fraction*d.x,2)+pow(a.y+nearest_fraction*d.y,2));
    if(closest<=c[18]){double qb=2*(a.x*d.x+a.y*d.y),qc=a.x*a.x+a.y*a.y-c[18]*c[18];satellite_fraction=clampd((-qb-sqrt(mx(qb*qb-4*dd*qc,0)))/mx(2*dd,1e-30),0,1);}
   }
   fraction=mn(fraction,satellite_fraction);
  }
  if(c[SHIELD_PRESSURE_PROBE_ENABLED]&&old.x<c[SHIELD_PRESSURE_PROBE_X]&&np.x>=c[SHIELD_PRESSURE_PROBE_X]&&dx>0){
   double f=(c[SHIELD_PRESSURE_PROBE_X]-old.x)/dx,y=old.y+f*dy;
   if(f<=fraction&&fabs(y)<=c[SHIELD_PRESSURE_PROBE_HALFHEIGHT]){p[35]+=p[11];p[36]+=p[11]*p[9]*mx(vel.x+f*(nv.x-vel.x),0);p[37]+=1;}
  }
  if(c[50]&&c[26]){
   if(!p[32]){double f=exposure_crossing(c,old,np,now,h,tn.rp);if(f<=fraction&&f<=1){p[32]=1;p[33]=1;}}
   if(!p[25]){double f=boundary_crossing(c,old,np,now,h,tn.rp);if(f<=fraction&&f<=1){
    V point=v3(old.x+f*dx,old.y+f*dy,0),normal=boundary_normal(c,point),inner=add(point,mul(normal,-1e-8*c[0]));MagOut fo;TimeState tf=ts_make(c,now+f*h);V field=magnetic(c,s,&pr,inner,&tf,&fo);
    p[25]=1;p[26]=atan2(point.y,-point.x)*57.29577951308232;p[27]=fabs(dot(field,normal))/mx(norm(field),1e-30);p[28]=fabs(nv.z)/mx(norm(nv),1e-30);
   }}
   double shell=1.5*c[0];
   if(!p[24]&&norm(old)>shell&&minimum<=shell){double qb=2*(old.x*dx+old.y*dy),qc=dot(old,old)-shell*shell,f=clampd((-qb-sqrt(mx(qb*qb-4*denom*qc,0)))/mx(2*denom,1e-30),0,1);
    if(f<=fraction){V point=v3(old.x+f*dx,old.y+f*dy,0);p[24]=1;p[29]=1;p[30]=asin(clampd(dot(point,axis(c[2],c[3]))/mx(norm(point),1e-30),-1,1))*57.29577951308232;p[31]=point.x<0;}}
  }
  double plane=c[45]*c[0];
  if(c[58]){if(!measured){double f=exposure_crossing(c,old,np,now,h,tn.rp);if(f<=fraction&&f<=1){measured=1;if(p[12]==0||c[47]){number+=p[11];energy+=p[11]*0.5*p[9]*dot(nv,nv);deflection=acos(clampd(dot(initial,nv)/mx(norm(initial)*norm(nv),1e-30),-1,1))*57.29577951308232;count++;}}}}
  else if(!measured&&old.x<plane&&np.x>=plane&&dx>0){double f=(plane-old.x)/dx,y=old.y+f*dy;if(f<=fraction&&fabs(y)<=c[46]*c[0]){measured=1;if(p[12]==0||c[47]){number+=p[11];energy+=p[11]*0.5*p[9]*dot(nv,nv);deflection=acos(clampd(dot(initial,nv)/mx(norm(initial)*norm(nv),1e-30),-1,1))*57.29577951308232;count++;}}}
  pos=np;vel=nv;if(fraction<=1){pos=v3(old.x+fraction*dx,old.y+fraction*dy,0);sat_hit=satellite_fraction<planet_fraction;hit=!sat_hit;break;}
  remaining-=h;elapsed+=h;steps++;
  if(pos.x<c[38]||pos.x>c[39]||fabs(pos.y)>c[40])break;
 }
 p[0]=pos.x;p[1]=pos.y;p[2]=pos.z;p[3]=vel.x;p[4]=vel.y;p[5]=vel.z;p[13]=measured;
 p[15]=error;p[16]=!hit&&!sat_hit&&!(pos.x<c[38]||pos.x>c[39]||fabs(pos.y)>c[40]);p[17]=hit;p[18]=number;p[19]=energy;p[20]=count;p[21]=deflection;p[22]=angle;p[23]=elapsed;p[38]=sat_hit;
}
#ifdef __CUDACC__
extern "C" __global__ void advance_particles(const double*c,const double*s,double*p,int n){int i=blockIdx.x*blockDim.x+threadIdx.x;if(i<n)advance_one(c,s,p+i*SHIELD_PARTICLE_STRIDE);}
#endif
