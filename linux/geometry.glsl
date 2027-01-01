// The camera and IMU constants are shared with projection.blood.
layout(binding=0) uniform sampler2D y0;
layout(binding=1) uniform sampler2D uv0;
layout(binding=2) uniform sampler2D y1;
layout(binding=3) uniform sampler2D uv1;
layout(std430,binding=4) buffer Ring {
    vec4 field[2048], matches[1024], depth[1024], cut[2048];
    vec2 strip[1024*65];
    float scores[1024][37];
};
mat3 basis(uint i) { return mat3(p[i].xyz,p[i+1].xyz,p[i+2].xyz); }
float sampleY(vec2 uv,uint j) {
    float y=j==0u ? textureLod(y0,uv,0).r : textureLod(y1,uv,0).r;
    return (y*(65535.0/64.0)-64.0)/876.0;
}
vec3 sample10(vec2 uv,uint j) {
    float y=sampleY(uv,j);
    uv.x+=0.5/p[0].z;
    vec2 chroma=j==0u ? textureLod(uv0,uv,0).rg : textureLod(uv1,uv,0).rg;
    chroma=(chroma*(65535.0/64.0)-512.0)/896.0;
    return vec3(y+1.5748*chroma.y,y-0.187324*chroma.x-0.468124*chroma.y,y+1.8556*chroma.x);
}
vec2 lens_uv(uint at,vec3 d,float radial,float angle) {
    float x=angle*angle;
    vec4 k=p[at+1];
    float r=angle*(1.0+x*(k.x+x*(k.y+x*(k.z+x*(k.w+x*p[at+2].x)))));
    return p[at].zw+p[at].xy*d.xy*(r/max(radial,1e-8));
}
vec4 lookup_ring(vec3 b) {
    float x=(atan(b.z,b.x)*(1.0/6.283185307)+1.0)*2048.0;
    uint i=uint(x);
    return mix(field[i&2047],field[(i+1)&2047],fract(x));
}
