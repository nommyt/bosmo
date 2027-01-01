// Rosmo tracking.embedding.v1. One group per candidate patch.
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Model { float w[]; };
layout(std430,binding=1) writeonly buffer Features { float result[]; };
shared vec3 rgb[361];
shared float features[1936], pooled[400], code[24];
void main() {
    uint id=gl_LocalInvocationIndex;
    uint candidate=gl_WorkGroupID.x;
    vec2 grid=(vec2(candidate%5,candidate/5)-2.0)*p[0].z;
    bool extended=p[16].x>0.0;
    float scale=1.0;
    uint base=candidate*(extended?48:24);
    if(extended) {
        grid=vec2(float(candidate%11)-5.0,float((candidate/11)%7)-3.0);
        grid*=16.0*p[16].x*vec2(1.0/p[16].y,0.75);
        scale=candidate<77?0.8:(candidate>=154?1.25:1.0);
    }
    for(uint i=id;i<361;i+=256) {
        uint x=i%19,y=i/19;
        vec3 v=vec3(0);
        if(x>0&&x<18&&y>0&&y<18) {
            vec2 xy=((vec2(x,y)-9.0)*scale+grid)*p[0].xy;
            vec3 ray=basis(1u)*vec3(xy.x,1.0,-xy.y);
            uint j=ray.y>0.0?1u:0u;
            vec3 d=basis(4u+j*3u)*ray;
            uint at=10u+j*3u;
            float r=max(length(d.xy),1e-8);
            float a=atan(r,d.z), t=a*a;
            vec4 k=p[at+1];
            float radius=a*(1.0+t*(k.x+t*(k.y+t*(k.z+t*(k.w+t*p[at+2].x)))));
            vec2 uv=clamp(p[at].zw+p[at].xy*d.xy*(radius/r),0.001,0.999);
            bool proxy=p[0].w>0.0;
            if(proxy) uv.x=(uv.x+float(j))*0.5;
            float f=proxy?255.0:(65535.0/256.0);
            float l=((j==0u?textureLod(y0,uv,0).r:textureLod(y1,uv,0).r)*f-16.0)/219.0;
            vec2 c=((j==0u?textureLod(uv0,uv,0).rg:textureLod(uv1,uv,0).rg)*f-128.0)/224.0;
            v=saturate(vec3(l+1.5748*c.y,l-0.187324*c.x-0.468124*c.y,l+1.8556*c.x));
            v=(v-vec3(0.485,0.456,0.406))/vec3(0.229,0.224,0.225);
        }
        rgb[i]=v;
    }
    barrier();
    // Keep coarse layout and color to distinguish people wearing
    // different jackets. Reuse the exact crop the model sees.
    if(extended && id<20) {
        uint width=id<16?4u:8u;
        uint off=20+(id<16?4*(id%4+19*(id/4)):8*(id%2+19*((id-16)/2)));
        vec3 block=vec3(0);
        for(uint j=0;j<width;j++) for(uint k=0;k<width;k++) block+=rgb[off+j*19+k];
        block/=float(width*width);
        if(id<16) result[base+24+id]=dot(block,vec3(.213,.715,.072));
        else {
            result[base+40+id-16]=block.r-block.g;
            result[base+44+id-16]=block.b-block.g;
        }
    }
    for(uint i=id;i<1936;i+=256) {
        uint c=i/121,x=i%11,y=(i/11)%11;
        float s=0.0;
        if(x>0&&x<10&&y>0&&y<10) {
            uint pos=2*((y-1)*19+x-1);
            s=w[432+c];
            for(uint k=0;k<9;k++) {
                uint n=c*27+k;
                s+=dot(rgb[pos+k/3*19+k%3],vec3(w[n],w[n+9],w[n+18]));
            }
            s=s*clamp(s+3.0,0.0,6.0)*(1.0/6.0);
        }
        features[i]=s;
    }
    barrier();
    for(uint i=id;i<400;i+=256) {
        uint c=i/25, pos=121*c+2*((i/5)%5*11+i%5);
        float s=w[592+c];
        for(uint k=0;k<9;k++) s+=features[pos+k/3*11+k%3]*w[448+c*9+k];
        pooled[i]=max(s,0.0);
    }
    barrier();
    if(id<24) {
        float x=w[10208+id];
        for(uint k=0;k<400;k++) x+=pooled[k]*w[608+400*id+k];
        code[id]=x;
    }
    barrier();
    if(id<24) {
        float len2=0.0;
        for(uint k=0;k<24;k++) len2+=code[k]*code[k];
        result[base+id]=code[id]*inversesqrt(max(len2,1e-24));
    }
}
