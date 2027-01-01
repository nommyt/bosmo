vec4 fisheye(vec3 ray, uint lens) {
    vec3 d=basis(5u+lens*3u)*ray;
    if(d.z < -0.075) return vec4(0.0);
    float radial=length(d.xy);
    float angle=atan(radial,d.z);
    vec2 uv=lens_uv(11u+lens*3u,d,radial,angle);
    float alpha=smoothstep(-0.054,0.054,1.570796327-angle);
    return vec4(sample10(uv,lens),alpha);
}
// Sample the original lens images at monitor resolution even when
// inspecting a small region. Delivery never uses these UI controls.
vec2 frame_point(uvec2 id) {
    vec2 point=vec2(id)+0.5;
    if(sequence && p[0].w>0.0 && p[5].w>0.0)
        point=(point-0.5*p[0].xy)*p[5].w+vec2(p[3].w,p[4].w)*p[0].xy;
    return point;
}
vec3 body(uvec2 id) {
    vec2 xy=(frame_point(id)-0.5*p[0].xy)*vec2(1,-1);
    vec3 ray=vec3(xy.x*p[1].y,1.0,xy.y*p[1].y);
    if (p[1].x==3.0) {
        vec2 a=xy*vec2(6.283185307,3.141592654)/p[0].xy;
        ray=vec3(sin(a.x)*cos(a.y),cos(a.x)*cos(a.y),sin(a.y));
    } else if(p[1].z>0) {
        float k=p[1].z;
        vec2 pos=2.0*xy/p[0].xy;
        float u=pos.x*pos.x, v=pos.y*pos.y;
        // Action correction tapers to zero at the corresponding
        // border. See view_ray for CPU tracking and picking.
        float center=max(0.0,1.0-1.25*u);
        ray.xz*=1.0+p[1].w*(vec2(0.072-0.016*(1.0-v)*center*center,0.050)-vec2(0.258,0.112)*v+
            vec2(0.034,0.049)*v*v+u*(vec2(0.112,0.019)*v-vec2(0.035,0.029)));
        float r2=dot(ray.xz,ray.xz);
        float d=(k+sqrt(1.0+(1.0-k*k)*r2))/(1.0+r2);
        ray=vec3(ray.x*d,d-k,ray.z*d);
    }
    return ray;
}
vec3 disagreement(vec3 left,vec3 right);
vec3 fixed_view(vec3 b) {
    vec4 first=fisheye(b,b.y>0.0?1u:0u);
    vec3 color=first.xyz;
    if (abs(b.y)<0.12) {
        vec4 other=fisheye(b,b.y>0.0?0u:1u);
        color=(color*first.w+other.xyz*other.w)/max(first.w+other.w,1e-6);
    }
    vec3 rgb=grade(color);
    if (sequence && p[0].w>0.0 && p[2].w==1.0 && abs(b.y)<0.00625)
        return mix(rgb,disagreement(fisheye(b,0u).xyz,fisheye(b,1u).xyz),
                   0.88*(1.0-smoothstep(0.003,0.00625,abs(b.y))));
    return rgb;
}

// Color the ungraded luma mismatch at the actual moving cut.
// The wider shoulders fade into the picture for visual context.
vec3 disagreement(vec3 left,vec3 right) {
    float e=abs(dot(left-right,vec3(0.2126,0.7152,0.0722)))*255.0;
    vec3 cool=vec3(0.04,0.87,0.83),mid=vec3(1.0,0.78,0.16);
    vec3 tint=mix(mix(cool,mid,smoothstep(2.0,8.0,e)),
                    vec3(1.0,0.12,0.08),smoothstep(8.0,20.0,e));
    return tint;
}

vec3 projected(vec3 b) {
    if(!flow || (sequence && p[0].w>0.0 && p[2].w==2.0)) return fixed_view(b);
    vec3 axis=vec3(p[6].w,0.0,p[7].w);
    float shift_y=p[8].w;
    if((axis!=vec3(0.0) || shift_y!=0.0) && abs(b.y)<0.32) {
        vec3 delta=cross(axis,b)*smoothstep(0.0,0.24,0.32-abs(b.y));
        delta.y+=shift_y*smoothstep(0.0,0.13,0.20-abs(b.y));
        b=normalize(b+delta);
    }
    uint j=b.y>0.0?1u:0u;
    if(abs(b.y)>=0.19) return grade(fisheye(b,j).xyz);
    vec4 a=lookup_ring(b);
    float weight=smoothstep(0.0,0.15,0.19-abs(b.y));
    vec3 shift=vec3(-b.z*a.z,a.x,b.x*a.z)*weight;
    float bias=a.w*weight;
    float y=b.y-a.y;
    if(abs(y)>=0.00625) {
        float sign_y=y>0.0?1.0:-1.0;
        return grade(fisheye(normalize(b+shift*sign_y),y>0.0?1u:0u).xyz+bias*sign_y);
    }
    vec3 a0=fisheye(normalize(b-shift),0u).xyz-bias;
    vec3 a1=fisheye(normalize(b+shift),1u).xyz+bias;
    vec3 view=grade(mix(a0,a1,smoothstep(-0.00625,0.00625,y)));
    if(sequence && p[0].w>0.0 && p[2].w==1.0)
        return mix(view,disagreement(a0,a1),0.88*(1.0-smoothstep(0.003,0.00625,abs(y))));
    return view;
}
vec3 pixel(uvec2 id) {
    vec3 ray=body(id);
    vec3 center=basis(2u)*ray;
    if(p[26].w==0.0) return projected(normalize(center));
    vec3 step=(basis(27u)*ray)*0.2;
    vec3 sum=vec3(0.0);
    for(int j=-2;j<=2;++j)
        sum+=projected(normalize(center+float(j)*step));
    return sum*0.2;
}

// Negative selects the outgoing pixel. Nonnegative selects the
// incoming pixel at the returned x coordinate. Slides wrap only at
// the moving boundary. Use the same geometry for all output ratios.
int reveal(uvec2 id,vec2 wh,uint kind,float t) {
    vec2 p=(vec2(id)+0.5)/wh;
    vec2 q=(2.0*p-1.0)*wh;
    int x=int(id.x),w=int(wh.x),d=int(round(t*wh.x));
    bool take=true;
    switch(kind) {
        case 2: take=p.x<t; break;
        case 5: return x>=w-d?x+d-w:-1;
        case 6: return x<d?x+w-d:-1;
        case 7: take=dot(q,q)<t*t*dot(wh,wh); break;
        case 8: take=p.x>=1.0-t; break;
        case 9: take=p.y<t; break;
        case 10: take=abs(2.0*p.x-1.0)<t; break;
        case 11: take=p.x+p.y<2.0*t; break;
    }
    return take?x:-1;
}

layout(local_size_x=16,local_size_y=8) in;
layout(std430,binding=1) writeonly buffer OutputFrame { uint dst[]; };
layout(binding=0,rgba16f) uniform image2D layer;
layout(std430,binding=7) readonly buffer Caption { uint mask[]; };
uniform vec4 title;
uniform bool yellow;
shared vec3 yuv[128];

vec3 composite(uvec2 id,uint side) {
    vec3 rgb;
    if(side==2u) {
        uint kind=uint(p[26].y);
        float t=p[26].z;
        int x=reveal(id,p[0].xy,kind,t);
        if(x<0) {
            int d=int(round(t*p[0].x));
            ivec2 src=ivec2(id);
            src.x+=kind==5u?d:kind==6u?-d:0;
            rgb=imageLoad(layer,src).rgb;
        } else {
            rgb=pixel(uvec2(x,id.y));
            vec3 previous=imageLoad(layer,ivec2(id)).rgb;
            if(kind==1u || kind>=12u) rgb=mix(previous,rgb,t);
            if(kind==3u || kind==4u) {
                vec3 fade=vec3(kind==4u?1.0:0.0);
                rgb=t<0.5?mix(previous,fade,2.0*t):mix(fade,rgb,2.0*t-1.0);
            }
        }
    } else rgb=pixel(id);
    ivec2 local=ivec2(frame_point(id))-ivec2(title.xy);
    if(all(greaterThanEqual(local,ivec2(0))) && all(lessThan(local,ivec2(title.zw)))) {
        int i=local.y*int(title.z)+local.x;
        vec2 alpha=unpackUnorm4x8(mask[i>>1]>>((i&1)*16)).xy;
        vec3 ink=yellow?vec3(1.0,217.0/255.0,72.0/255.0):vec3(1.0);
        rgb=rgb*alpha.y+ink*alpha.x;
    }
    return rgb;
}

void main() {
    uvec2 id=gl_GlobalInvocationID.xy;
    uint w=uint(p[0].x), h=uint(p[0].y), i=id.y*w+id.x;
    uint side=sequence?uint(p[26].x):0u;
    bool valid=id.x<w && id.y<h;
    if(side==1u) {
        if(valid) imageStore(layer,ivec2(id),vec4(pixel(id),1.0));
        return;
    }
    vec3 rgb=valid?composite(id,side):vec3(0.0);
    if(p[0].w>0.0) {
        if(valid) dst[i]=packUnorm4x8(vec4(rgb,1.0));
        return;
    }
    // Each even column owns one pair of little-endian P010 words.
    // Out-of-range invocations still take part in the workgroup barrier.
    uint k=gl_LocalInvocationIndex;
    float y=dot(rgb,vec3(0.2126,0.7152,0.0722));
    yuv[k]=vec3(y,rgb.b-y,rgb.r-y);
    barrier();
    if(!valid || (id.x&1u)!=0u) return;
    uvec2 luma=uvec2(round(64.0+876.0*vec2(y,yuv[k+1].x)));
    dst[i/2u]=(luma.x<<6)|(luma.y<<22);
    if((id.y&1u)!=0u) return;
    vec2 c=(yuv[k]+yuv[k+1]+yuv[k+16]+yuv[k+17]).yz*0.25;
    uvec2 uv=uvec2(round(512.0+c*vec2(448.0/0.9278,448.0/0.7874)));
    dst[(w*h+(id.y/2u)*w+id.x)/2u]=(uv.x<<6)|(uv.y<<22);
}
