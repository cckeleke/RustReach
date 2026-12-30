// All motion coordinates are in source pixels. Direction: current -> previous.
Texture2D<float4> current : register(t0);
Texture2D<float4> previous : register(t1);
Texture2D<float4> field : register(t2);
cbuffer Tuning : register(b0) { float strength; };
SamplerState linearClamp : register(s0);
float4 vertex(uint id:SV_VertexID, out float2 uv:TEXCOORD0):SV_Position {
  uv=float2((id<<1)&2,id&2);
  return float4(uv.x*2-1,1-uv.y*2,0,1);
}
float2 pixel() {
  uint w,h; current.GetDimensions(w,h);
  return 1.0/float2(w,h);
}
float3 sampleNow(float2 p) { return current.SampleLevel(linearClamp,p,0).rgb; }
float3 sampleOld(float2 p) { return previous.SampleLevel(linearClamp,p,0).rgb; }
float diff(float3 a,float3 b) {return dot(abs(a-b),float3(.30,.55,.15));}
float cost(float2 uv,float2 v) {
  float s=0;
  [unroll] for(int i=-1;i<=1;i++) {
    float2 p=uv+float2(i*3,0)*pixel();
    s+=diff(sampleNow(p),sampleOld(p+v));
    p=uv+float2(0,i*3)*pixel();
    s+=diff(sampleNow(p),sampleOld(p+v));
  }
  return s/6;
}
float4 motion(float4 pos:SV_Position,float2 uv:TEXCOORD0):SV_Target {
  float best=cost(uv,0), initial=best;
  // Mark unchanged tiles separately from uncertain motion. A changed pixel
  // inside a quiet tile is always resolved from the latest frame.
  if(best<.018) return float4(0,0,0,1);
  float2 offset=0;
  // Prefer small, exact translations on scrolling text and repeated patterns.
  [loop] for(int j=1;j<=6;j++) {
    [loop] for(int a=0;a<4;a++) {
      float2 q=(a<2?float2(a?1:-1,0):float2(0,a==2?1:-1))*j;
      float c=cost(uv,q*pixel());
      if(c<best) { best=c; offset=q; }
    }
    if(best<.004) return float4(offset,1,0);
  }
  [loop] for(int stepSize=16;stepSize>0;stepSize>>=1) {
    float2 base=offset;
    [loop] for(int i=0;i<8;i++) {
      float2 q=base+float2(i<3?-1:i<5?0:1,i<3?i-1:i<5?(i==3?-1:1):i-6)*stepSize;
      float c=cost(uv,q*pixel());
      if(c<best) { best=c; offset=q; }
    }
  }
  return float4(offset, best<min(.08,initial*.45)?1:0,0);
}
float3 resolve(float2 uv,float2 delta) {
  float3 c=sampleNow(uv);
  if(!MID) return c;
  float4 tile=field.SampleLevel(linearClamp,uv,0);
  if(tile.w>.01 || tile.z<.92) return c;
  float3 old=sampleOld(uv);
  if(diff(old,c)<.015) return c;
  float3 m=tile.xyz;
  float2 h=m.xy*.5*delta;
  float3 a=sampleNow(uv-h),b=sampleOld(uv+h);
  // Keep uncertain edges and scene changes on real pixels.
  float mismatch=diff(a,b);
  // Repeated glyphs and high contrast edges must agree more closely.
  return mismatch < (diff(c,old)>.32 ? .025 : .055) ? (a+b)*.5 : c;
}
float4 outputFrame(float4 pos:SV_Position,float2 uv:TEXCOORD0):SV_Target {
  float2 d=pixel();
  float3 c=resolve(uv,d);
  if(SCALE) {
    float3 l=resolve(uv-float2(d.x,0),d),r=resolve(uv+float2(d.x,0),d);
    float3 t=resolve(uv-float2(0,d.y),d),b=resolve(uv+float2(0,d.y),d);
    float3 lo=min(min(l,r),min(t,b)), hi=max(max(l,r),max(t,b));
    float wx=1/(.05+diff(l,r)),wy=1/(.05+diff(t,b));
    float3 blur=((l+r)*wx+(t+b)*wy)*(.5/(wx+wy));
    float gain=strength*(1-.45*smoothstep(.35,.9,diff(lo,hi)));
    c=clamp(c+gain*(c-blur),min(c,lo),max(c,hi));
  }
  return float4(c,1);
}
