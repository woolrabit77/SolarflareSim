/* Same prescribed-field Float64 Boris model as particle_engine.gd.
 * No fast-math, reduced gyro limit, absorption bypass or artificial shielding.
 * Used unchanged by the compiled CPU reference and NVRTC CUDA kernel. */
#ifndef __CUDACC__
#include <math.h>
#define F static inline
#else
#define F __device__ __forceinline__
#endif
typedef struct {double x,y,z;} V;
F V v3(double x,double y,double z){V v={x,y,z};return v;}
F V add(V a,V b){return v3(a.x+b.x,a.y+b.y,a.z+b.z);}
F V mul(V a,double b){return v3(a.x*b,a.y*b,a.z*b);}
F double dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
F double norm(V a){return sqrt(dot(a,a));}
F V cross(V a,V b){return v3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x);}
F double mn(double a,double b){return a<b?a:b;}
F double mx(double a,double b){return a>b?a:b;}
F double clampd(double a,double b,double c){return mn(mx(a,b),c);}
F V axis(double degrees,double elevation){double a=degrees*0.017453292519943295,e=elevation*0.017453292519943295;return v3(cos(a)*cos(e),sin(a)*cos(e),sin(e));}
F V dipole(V r,V m,double radius){double d=norm(r),mu=1.25663706212e-6/(4*3.14159265358979323846);if(d<radius)return mul(m,2*mu/pow(radius,3));V n=mul(r,1/mx(d,1e-30));return mul(add(mul(n,3*dot(m,n)),mul(m,-1)),mu/pow(d,3));}
F V satpos(const double*c,double t){if(c[22]==1)return v3(-1.5e9,0,0);if(c[22]==2){double r=42164000.0,w=sqrt(6.67430e-11*c[24]/pow(r,3));return mul(axis(c[23]+w*t*57.29577951308232,0),r);}return v3(-c[20],c[21],0);}
F V satellite(const double*c,const double*s,V p,double t){
 if(!c[27]||!c[28])return v3(0,0,0);
 V r=add(p,mul(satpos(c,t),-1)),a=axis(c[16],c[17]),m=mul(a,c[15]);
 if(c[25]==0)return dipole(r,m,c[18]);
 if(c[25]==2){V o=mul(a,c[18]*1.5);return add(dipole(add(r,o),m,c[18]*0.5),dipole(add(r,mul(o,-1)),mul(m,-1),c[18]*0.5));}
 if(c[25]==1){double axial=dot(r,a);V radial=add(r,mul(a,-axial));double rho=norm(radial);if(rho<1e-20||pow(rho-c[18],2)+axial*axial>pow(c[18]*0.25,2))return v3(0,0,0);return mul(cross(a,radial),1.25663706212e-6*c[19]/(6.28318530717958647692*rho*rho));}
 V result=v3(0,0,0);for(int i=0;i<(int)c[49];i++){const double*q=s+i*6;result=add(result,dipole(add(r,v3(-q[0],-q[1],0)),mul(axis(q[4],q[5]),q[3]),q[2]));}return result;
}
F void wind(const double*c,double t,double x,V*b,V*e){
 double travel=c[29]?mx(c[4]*149597870700.0+x-695700000.0,0)/c[33]:(x-c[38])/c[33];
 int storm=c[30]&&t>=c[31]+travel&&t<c[31]+travel+c[32];
 int present=!c[29]||t>=mx(c[4]*149597870700.0+x-695700000.0,0)/c[5]||storm;
 if(!present){*b=v3(0,0,0);*e=v3(0,0,0);return;}
 V imf=mul(axis(storm?c[37]:c[10],c[11]),c[9]*(storm?c[35]:1));
 *b=v3(imf.x/(c[4]*c[4]),imf.y/c[4],imf.z/c[4]);
 V u=mul(axis(c[12],0),storm?c[33]:c[5]);*e=mul(cross(u,*b),-1);
}
F V magnetic(const double*c,const double*s,V p,double t){
 V b,e;wind(c,t,p.x,&b,&e);
 if(c[26])b=add(b,dipole(p,mul(axis(c[2],c[3]),c[1]*pow(c[0],3)*12.56637061435917295384/1.25663706212e-6),c[0]));
 return add(b,satellite(c,s,p,t));
}
F V boris(V v,V e,V b,double qm,double h){V he=mul(e,qm*h*0.5),vm=add(v,he),t=mul(b,qm*h*0.5),s=mul(t,2/(1+dot(t,t))),vp=add(vm,cross(vm,t));return add(add(vm,cross(vp,s)),he);}
F void advance_one(const double*c,const double*s,double*p){
 V pos=v3(p[0],p[1],p[2]),vel=v3(p[3],p[4],p[5]),initial=v3(p[6],p[7],p[8]);
 double dt=c[42],remaining=dt,elapsed=0,qm=p[10]/p[9],angle=0,number=0,energy=0,deflection=0;
 int steps=0,count=0,hit=0,measured=(int)p[13],error=0;
 int artificial=c[28]&&c[27]&&((c[25]==0||c[25]==2)?c[15]!=0:c[25]==1?c[19]!=0:0);
 if(c[28]&&c[27]&&c[25]==3)for(int i=0;i<(int)c[49];i++)artificial=artificial||s[i*6+3]!=0;
 while(remaining>dt*1e-12){
  if(steps>=(int)c[44]){error=1;break;}
  double now=c[41]+elapsed;V b=magnetic(c,s,pos,now);
  double gyro=fabs(qm)*norm(b),scale=mx(norm(pos),c[0]);
  if(artificial){V sr=add(pos,mul(satpos(c,now),-1));scale=mn(scale,mx(norm(sr),c[18]*0.25));if(c[25]==3)for(int i=0;i<(int)c[49];i++){const double*q=s+i*6;scale=mn(scale,mx(norm(add(sr,v3(-q[0],-q[1],0))),q[2]));}}
  double h=mn(remaining,c[43]/mx(gyro,1e-30));h=mn(h,0.08*scale/mx(norm(vel),1));
  V midpoint=v3(0,0,0),wm,bm;
  for(int retry=0;retry<12;retry++){
   midpoint=add(pos,mul(vel,h*0.5));midpoint.z=0;
   V wb;wind(c,now+h*0.5,midpoint.x,&wb,&wm);bm=magnetic(c,s,midpoint,now+h*0.5);
   double midgyro=fabs(qm)*norm(bm);if(midgyro*h<=c[43]*1.001)break;h=mn(h*0.5,c[43]/mx(midgyro,1e-30));
  }
  if(h<1e-16||!isfinite(h)){error=2;break;}
  V old=pos,nv=boris(vel,wm,bm,qm,h),np=add(midpoint,mul(nv,h*0.5));np.z=0;
  if(!isfinite(norm(nv))||norm(nv)>0.1*299792458.0){error=3;break;}
  angle=mx(angle,fabs(qm)*norm(bm)*h);
  double dx=np.x-old.x,dy=np.y-old.y,denom=dx*dx+dy*dy;
  double nearest=clampd(-(old.x*dx+old.y*dy)/mx(denom,1e-30),0,1);
  double minimum=sqrt(pow(old.x+nearest*dx,2)+pow(old.y+nearest*dy,2)),fraction=2;
  if(minimum<=c[0]){double qb=2*(old.x*dx+old.y*dy),qc=pow(norm(old),2)-c[0]*c[0];fraction=clampd((-qb-sqrt(mx(qb*qb-4*denom*qc,0)))/mx(2*denom,1e-30),0,1);}
  double plane=c[45]*c[0];
  if(!measured&&old.x<plane&&np.x>=plane&&dx>0){double f=(plane-old.x)/dx,y=old.y+f*dy;if(f<=fraction&&fabs(y)<=c[46]*c[0]){measured=1;if(p[12]==0||c[47]){number+=p[11];energy+=p[11]*0.5*p[9]*dot(nv,nv);deflection=acos(clampd(dot(initial,nv)/mx(norm(initial)*norm(nv),1e-30),-1,1))*57.29577951308232;count++;}}}
  pos=np;vel=nv;if(fraction<=1){pos=v3(old.x+fraction*dx,old.y+fraction*dy,0);hit=1;break;}
  remaining-=h;elapsed+=h;steps++;
  if(pos.x<c[38]||pos.x>c[39]||fabs(pos.y)>c[40])break;
 }
 p[0]=pos.x;p[1]=pos.y;p[2]=pos.z;p[3]=vel.x;p[4]=vel.y;p[5]=vel.z;p[13]=measured;
 p[15]=error;p[16]=!hit&&!(pos.x<c[38]||pos.x>c[39]||fabs(pos.y)>c[40]);p[17]=hit;p[18]=number;p[19]=energy;p[20]=count;p[21]=deflection;p[22]=angle;p[23]=elapsed;
}
#ifdef __CUDACC__
extern "C" __global__ void advance_particles(const double*c,const double*s,double*p,int n){int i=blockIdx.x*blockDim.x+threadIdx.x;if(i<n)advance_one(c,s,p+i*24);}
#endif
