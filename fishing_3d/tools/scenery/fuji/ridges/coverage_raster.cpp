// Isolated CPU geometry/alpha rasterizer; not a GPU screenshot.
#include <cmath>
#include <algorithm>
extern "C" void raster(int w,int h,int n,const float* v,const int* labels,const int* mats,const unsigned char* alpha,int ts,float* depth,unsigned char* visible,unsigned char* layers,const float* terrain,const unsigned char* target,int phase) {
  for(int t=0;t<n;++t) {
    const float *a=v+t*15,*b=a+5,*c=b+5;
    if(a[2]<=0||b[2]<=0||c[2]<=0) continue;
    float den=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1]);
    if(std::abs(den)<1e-8f) continue;
    int x0=std::max(0,(int)std::floor(std::min({a[0],b[0],c[0]}))),x1=std::min(w-1,(int)std::ceil(std::max({a[0],b[0],c[0]})));
    int y0=std::max(0,(int)std::floor(std::min({a[1],b[1],c[1]}))),y1=std::min(h-1,(int)std::ceil(std::max({a[1],b[1],c[1]})));
    if(x0>x1||y0>y1)continue;
    for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x){
      float xx=x+.5f,yy=y+.5f;
      float u=((b[1]-c[1])*(xx-c[0])+(c[0]-b[0])*(yy-c[1]))/den;
      float q=((c[1]-a[1])*(xx-c[0])+(a[0]-c[0])*(yy-c[1]))/den;
      float r=1-u-q;
      if(u<0||q<0||r<0)continue;
      float iz=u*a[2]+q*b[2]+r*c[2]; int pix=y*w+x;
      if(phase && (target[pix]!=1||iz<=terrain[pix]))continue;
      int mat=mats[t];
      if(mat>=0){
        float s=(u*a[2]*a[3]+q*b[2]*b[3]+r*c[2]*c[3])/iz;
        float z=(u*a[2]*a[4]+q*b[2]*b[4]+r*c[2]*c[4])/iz;
        int si=std::clamp((int)((s-std::floor(s))*ts),0,ts-1),zi=std::clamp((int)((z-std::floor(z))*ts),0,ts-1);
        if(alpha[(mat*ts+zi)*ts+si]<102)continue;
      }
      if(phase && labels[t]>1)layers[pix]|=(1<<(labels[t]-2));
      if(iz>depth[pix]){depth[pix]=iz;visible[pix]=labels[t];}
    }
  }
}
