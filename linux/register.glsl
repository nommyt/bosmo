// One group per requested 12x12 tile. Compare every offset in [-13,13]
// and refine the strongest isolated peak to subpixel precision.
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Reference { uint source[]; };
layout(std430,binding=1) readonly buffer Render { float gray[]; };
layout(std430,binding=3) writeonly buffer Results { vec4 matches[]; };
uniform uint width, cols;
shared float ref[144], window[1444], quality[729];
float refine(float a,float b,float c) {
    return clamp(0.5*(c-a)/max(2.0*b-a-c,1e-6),-0.5,0.5);
}
void main() {
    uint lane=gl_LocalInvocationIndex, group=gl_WorkGroupID.x;
    uint pos=uint(p[group/4u][group%4u]);
    uint base=(20u+12u*(pos/cols))*width+20u+12u*(pos%cols);
    if(lane<144u) {
        uint at=base-6u*width-6u+lane/12u*width+lane%12u;
        ref[lane]=float((source[at/4u]>>(8u*(at%4u)))&255u);
    }
    for(uint i=lane;i<1444u;i+=256u) window[i]=gray[base-19u*width-19u+i/38u*width+i%38u];
    barrier();
    for(uint i=lane;i<729u;i+=256u) {
        uint anchor=i/27u*38u+i%27u;
        vec2 sum=vec2(0),sq=vec2(0);
        float ab=0;
        for(uint j=0u;j<144u;j++) {
            vec2 z=vec2(ref[j],window[anchor+j/12u*38u+j%12u])-128.0;
            sum+=z; sq+=z*z; ab+=z.x*z.y;
        }
        vec2 v=max(sq-sum*sum/144.0,0.0);
        quality[i]=min(v.x,v.y)>1296.0 ? (ab-sum.x*sum.y/144.0)*inversesqrt(v.x*v.y) : -2.0;
    }
    barrier();
    if(lane!=0u) return;
    int best=0;
    for(int i=1;i<729;i++) if(quality[i]>quality[best]) best=i;
    ivec2 at=ivec2(best%27,best/27);
    float peak=quality[best];
    if(peak<0.8 || any(equal(at,ivec2(0))) || any(equal(at,ivec2(26)))) {
        matches[group]=vec4(0);
        return;
    }
    float next=-1;
    for(int i=0;i<729;i++)
        if(any(greaterThan(abs(ivec2(i%27,i/27)-at),ivec2(2)))) next=max(next,quality[i]);
    vec2 delta=vec2(refine(quality[best-1],peak,quality[best+1]),refine(quality[best-27],peak,quality[best+27]));
    matches[group]=vec4(vec2(at-13)+delta,peak,peak-next);
}
