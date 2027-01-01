// Same nine passes and ring layout as flow.blood. Shared arrays plus
// workgroup barriers also work on devices with subgroups narrower than 32.
const float step_y=0.002,step_a=6.283185307/1024.0;
uniform float history,level;
shared float cost[37],seam;
shared vec2 tile[325],pathA[32],pathB[32],gradient[32];
shared vec4 Hessian[32],baseShift,update;
shared vec3 residual[32];
vec3 azimuth(uint i) {
    float a=float(i)*step_a;
    return vec3(cos(a),0.0,sin(a));
}
float luma(vec3 b,uint j) {
    vec3 d=basis(5u+3u*j)*b;
    float r=length(d.xy);
    return sampleY(lens_uv(11u+3u*j,d,r,atan(r,d.z)),j);
}
#if PASS == 0 // strip_luma
layout(local_size_x=64) in;
void main() {
    uint i=gl_GlobalInvocationID.x;
    vec3 b=azimuth(i/65u);
    b.y=(float(i%65)-32.0)*step_y;
    strip[i]=vec2(luma(b,0u),luma(b,1u));
}
#endif
float minimum_at(int lo,int hi) {
    int k=lo;
    for(int i=lo+1;i<=hi;++i) if(cost[i]<cost[k]) k=i;
    if(k==lo || k==hi) return float(k);
    float l=cost[k-1],r=cost[k+1];
    return float(k)+clamp(0.5*(l-r)/max(1e-6,l+r-2.0*cost[k]),-0.5,0.5);
}
// The 37 symmetric offsets span -22 to +14 cells, matching the
// Osmo overlap. Clipping keeps a nearby occluder from driving a row.
#if PASS == 1 // match_ring
layout(local_size_x=37) in;
void main() {
    uint i=gl_WorkGroupID.x, lane=gl_LocalInvocationIndex;
    for(uint j=lane;j<325;j+=37)
        tile[j]=strip[((i+j/65-2)&1023)*65+j%65];
    barrier();
    {
        int d=int(lane)-22;
        float error=0.0,detail=0.0;
        for(int y=0;y<5;++y) for(int x=26;x<=38;++x) {
            int a=y*65+x-d, b=y*65+x+d;
            float da=tile[a+1].x-tile[a-1].x,db=tile[b+1].y-tile[b-1].y;
            detail+=min(min(abs(da),abs(db)),0.1);
            error+=min(abs(tile[a].x-tile[b].y),0.16)+0.35*min(abs(da-db),0.12);
        }
        scores[i][lane]=min(error,5.0)+0.012*abs(float(d))+0.004*float(d*d)/(1.0+3.0*detail);
    }
}
#endif
// Bidirectional dynamic programming. Two hypotheses per lane, xy for direction.
vec2 neighbors(uint i,uint k,uint h) {
    return vec2(scores[(i-k)&1023][h],scores[(i+k)&1023][h]);
}
#if PASS == 2 // trace_depth
layout(local_size_x=19) in;
void main() {
    uint i=gl_WorkGroupID.x, lane=gl_LocalInvocationIndex;
    uint a=lane*2u,b=min(a+1u,36u);
    vec2 ca=vec2(0),cb=vec2(0);
    for(uint k=28;k>0;--k) {
        vec2 va=ca+neighbors(i,k,a),vb=cb+neighbors(i,k,b);
        pathA[lane]=va; pathB[lane]=vb;
        barrier();
        vec2 left=pathB[lane==0u?0u:lane-1u];
        vec2 right=pathA[min(lane+1u,18u)];
        barrier();
        ca=min(va,1.25+min(left,vb));
        cb=lane==18?ca:min(vb,1.25+min(va,right));
    }
    cost[a]=scores[i][a]+ca.x+ca.y;
    if(b!=a) cost[b]=scores[i][b]+cb.x+cb.y;
    barrier();
    if(lane==0) {
        float d=minimum_at(0,36);
        matches[i]=vec4(d-22.0,1.0,0.0,0.0);
    }
}
#endif
vec2 pair_at(int i,float x,float d) {
    vec2 pos=clamp(32.0+x+vec2(-d,d),0.0,63.999);
    uint start=uint(65*(i&1023));
    uvec2 a=uvec2(pos);
    return mix(vec2(strip[start+a.x].x,strip[start+a.y].y),vec2(strip[start+a.x+1].x,strip[start+a.y+1].y),fract(pos));
}
float delta(vec2 v) { return v.x-v.y; }
#if PASS == 3 // fit_depth
layout(local_size_x=16) in;
void main() {
    uint i=gl_WorkGroupID.x, lane=gl_LocalInvocationIndex;
    vec2 v=vec2(0);
    for(int k=-6;k<=6;++k) {
        vec2 a=matches[(i+uint(k))&1023].xy;
        v+=vec2(a.x,1.0)*a.y*(7.0-abs(float(k)));
    }
    float d=v.x/v.y;
    if(lane<13) {
        float t=0.5*(float(lane)-6.0);
        float e=0.014*t*t;
        for(int j=-1;j<=1;++j) for(int x=-3;x<=3;++x)
            e+=min(abs(delta(pair_at(int(i)+j,float(x),d+t))),0.13)*(1.0-0.15*abs(float(x)));
        cost[lane]=e;
    }
    barrier();
    if(lane==0) {
        float shift=clamp(d+0.5*(minimum_at(0,12)-6.0),-22.0,14.0)*step_y;
        vec4 old=vec4(0);
        float trust=0.0;
        if(history>0.0) {
            vec3 b=basis(23u)*azimuth(i);
            old=lookup_ring(b);
            trust=saturate(1.0-b.y*b.y/(0.035*0.035));
            float diff=old.x-shift;
            // Crossings can leave a completely different surface
            // at this azimuth. Stop pulling toward the old depth
            // between four and eight cells of disagreement.
            float decay=diff*diff/0.000064;
            float retain=1.0-smoothstep(4.0,8.0,abs(diff)/step_y);
            shift+=0.85*trust*retain*diff/(1.0+decay);
        }
        depth[i]=vec4(shift,old.y,old.z,trust);
    }
}
#endif
vec2 aligned(int i,float x,float d,float tangent) {
    vec2 c=pair_at(i,x,d);
    vec2 a=pair_at(i-1,x,d),b=pair_at(i+1,x,d);
    return mix(c,tangent<0.0?vec2(b.x,a.y):vec2(a.x,b.y),abs(tangent));
}
// Choose the cut independently from depth. Look at a three-sample
// envelope as well as the center so a thin branch casts a penalty.
#if PASS == 4 // score_cut
layout(local_size_x=15) in;
void main() {
    uint i=gl_WorkGroupID.x, lane=gl_LocalInvocationIndex;
    vec4 v=depth[i];
    float d=(depth[(i-1)&1023].x+2.0*v.x+depth[(i+1)&1023].x)/(4.0*step_y);
    if(lane<15) {
        float x=float(lane)-7.0;
        vec2 a=pair_at(int(i),x-1.0,d),b=pair_at(int(i),x,d),c=pair_at(int(i),x+1.0,d);
        vec2 range=max(max(a,b),c)-min(min(a,b),c);
        float e=0.9*min(range.x+range.y,0.4)+0.003*abs(x);
        e+=0.007*v.w*min(4.0,abs(x-v.y/step_y));
        for(int j=-2;j<=2;++j) {
            float weight=j==0?2.4:(abs(j)==1?1.0:0.3);
            e+=weight*min(0.18,abs(delta(pair_at(int(i),x+float(j),d))));
        }
        scores[i][lane]=e;
    }
}
#endif
#if PASS == 5 // route_cut
layout(local_size_x=15) in;
void main() {
    uint i=gl_WorkGroupID.x, lane=gl_LocalInvocationIndex;
    vec4 v=depth[i];
    float d=(depth[(i-1)&1023].x+2.0*v.x+depth[(i+1)&1023].x)/(4.0*step_y);
    vec2 prior=vec2(0);
    for(uint k=18;k>0;--k) {
        vec2 path=prior+neighbors(i,k,lane);
        pathA[lane]=path;
        barrier();
        vec2 left=pathA[lane==0u?0u:lane-1u];
        vec2 right=pathA[min(lane+1u,14u)];
        barrier();
        prior=min(path,0.075+min(left,right));
    }
    cost[lane]=scores[i][lane]+prior.x+prior.y;
    barrier();
    if(lane==0) seam=minimum_at(0,14)-7.0;
    barrier();
    if(lane<7) {
        float t=0.25*(float(lane)-3.0);
        float e=0.24*t*t;
        for(int j=-2;j<=2;++j) for(int k=-2;k<=2;++k)
            e+=min(abs(delta(aligned(int(i)+j,seam+float(k),d,t))),0.12);
        cost[15+lane]=e;
    }
    barrier();
    if(lane==0) {
        float t=clamp(0.25*(minimum_at(15,21)-18.0),-0.625,0.625);
        float diff=v.z/step_a-t;
        t+=v.w*0.62*diff/(1.0+16.0*diff*diff);
        float bias=0.0;
        for(int k=-2;k<=2;++k)
            bias+=clamp(delta(aligned(int(i),seam+float(k),d,t)),-0.048,0.048)*0.1;
        cut[i]=vec4(d*step_y,seam*step_y,t*step_a,bias);
    }
}
#endif
vec4 coarse_node(uint i) {
    i&=1023;
    vec4 dv=(matches[(i-1)&1023]+2.0*matches[i]+matches[(i+1)&1023])*0.25;
    return depth[i]+dv;
}
vec4 fine_prior(uint i) {
    vec4 c=coarse_node(i>>1u);
    return ((i&1u)!=0u)?mix(c,coarse_node((i>>1u)+1u),0.5):c;
}
// Sample the actual sensors again inside the blend. The strip is too
// coarse to resolve branches that fall between adjacent azimuths.
// Damped Lucas-Kanade on an 8 by 4 patch. The fine pass reads only
// the coarse solution, so it can use the old cut buffer for residuals.
#if PASS == 6 // refine_ring
layout(local_size_x=32) in;
void main() {
    uint i=gl_WorkGroupID.x, lane=gl_LocalInvocationIndex;
    bool fine=level>0.0;
    vec4 base;
    if(fine) {
        base=fine_prior(i);
    } else {
        float k=abs(float(lane)-10.0);
        vec4 w=max(vec4(3,5,5,11)-k,0.0);
        Hessian[lane]=cut[(i+lane-10)&1023]*w;
        barrier();
        if(lane==0u) {
            vec4 sum=vec4(0);
            for(int j=0;j<21;j++) sum+=Hessian[j];
            baseShift=sum/vec4(9,25,25,121);
        }
        barrier();
        base=baseShift;
    }
    // At fine resolution, use the transported estimate only once.
    // Re-sample a narrower patch centered on the resulting warp so
    // live detail can correct the prior, even on a fast crossing.
    vec4 start=base;
    for(uint pass=0;pass<(fine?2u:1u);++pass) {
        uint x=lane%8u,y=lane/8u;
        float da=step_a*(fine?0.5:1.0),dy=step_y*(fine?0.625:1.0);
        if(pass>0) dy=step_y*0.375;
        float a=(float(i)+(float(y)-1.5)*0.25)*da;
        vec3 b=vec3(cos(a),base.y+(float(x)-3.5)*dy,sin(a));
        vec3 shift=vec3(-b.z*base.z,base.x,b.x*base.z);
        vec2 pair=vec2(luma(b-shift,0u),luma(b+shift,1u));
        pathA[lane]=pair;
        barrier();
        vec2 dn=(pathA[lane+uint(x<7)]-pathA[lane-uint(x>0)])*(x==0||x==7?1.0:0.5);
        vec2 dt=(pathA[lane+8u*uint(y<3)]-pathA[lane-8u*uint(y>0)])*(y==0||y==3?1.0:0.5);
        vec2 g=vec2(dn.x+dn.y,dt.x+dt.y);
        float e=delta(pair)-2.0*base.w;
        float w=1.0/(1.0+400.0*e*e);
        Hessian[lane]=w*vec4(g.x*g.x,g.x*g.y,g.y*g.y,1.0);
        residual[lane]=w*e*vec3(g,1.0);
        gradient[lane]=w*g;
        barrier();
        if(lane==0u) {
            vec4 h=vec4(0);
            vec3 rhs=vec3(0);
            vec2 slope=vec2(0);
            for(int j=0;j<32;j++) {
                h+=Hessian[j]; rhs+=residual[j]; slope+=gradient[j];
            }
            vec2 r=rhs.xy;
            float bias=rhs.z;
            float ridge=fine?0.01:0.025;
            h.xz+=ridge;
            if(fine) {
                // Marginalize a damped brightness offset so exposure
                // differences on snow do not become spurious motion.
                float inv=1.0/(h.w+6.0);
                h.xyz-=slope.xxy*slope.xyy*inv;
                r-=slope*(bias*inv);
            }
            vec2 v=(h.zx*r-h.y*r.yx)/max(ridge*ridge,h.x*h.z-h.y*h.y);
            v*=inversesqrt(1.0+dot(v,v));
            if(fine) bias-=dot(slope,v);
            float limit=fine?0.02:0.04;
            vec4 dv=vec4(v.x*dy,0.0,v.y*da*0.25,0.5*clamp(bias/max(8.0,h.w),-limit,limit));
            if(fine) {
                // Transport the previous cut in camera coordinates. Fast
                // crossings and a change of depth release the prior.
                if(pass==0 && level>1.0) {
                    float theta=float(i)*da;
                    vec3 past=basis(23u)*vec3(cos(theta),base.y,sin(theta));
                    vec4 old=lookup_ring(past);
                    float gap=past.y-old.y;
                    vec4 diff=old-base-dv;
                    float trust=saturate(1.0-gap*gap/0.0025)/(1.0+diff.x*diff.x/0.000025);
                    // A flat patch has no new geometric evidence. Keep
                    // only the coarse pass's history on featureless snow.
                    float support=saturate((h.x+h.z-2.0*ridge)*800.0);
                    dv.x+=0.825*support*trust*diff.x;
                    dv.z+=0.68*support*trust*diff.z/(1.0+diff.z*diff.z/0.00000225);
                    dv.w+=0.5*trust*diff.w/(1.0+diff.w*diff.w/0.000144);
                }
                if(pass==0) update=dv;
                else cut[i]=(base-start)+dv;
            }
            else { depth[i]=base; matches[i]=dv; }
        }
        barrier();
        if(fine && pass==0) base+=update;
    }
}
#endif
#if PASS == 7 // finish_ring
layout(local_size_x=64) in;
void main() {
    uint i=gl_GlobalInvocationID.x;
    vec4 dv=(cut[(i-1)&2047]+2.0*cut[i]+cut[(i+1)&2047])*0.25;
    vec4 v=fine_prior(i)+dv;
    v.w=clamp(v.w,-0.044,0.044);
    field[i]=v;
}
#endif
