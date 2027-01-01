layout(local_size_x=64) in;
layout(std430,binding=1) writeonly buffer Measurements { vec4 dst[]; };
float luma(vec3 b,uint j) {
    vec3 d=basis(5u+3u*j)*b;
    float r=length(d.xy);
    return sampleY(lens_uv(11u+3u*j,d,r,atan(r,d.z)),j);
}
float gap(vec3 b,vec3 shift) {
    return luma(normalize(b-shift),0u)-luma(normalize(b+shift),1u);
}
void main() {
    uint i=gl_GlobalInvocationID.x;
    float a=(float(i)+0.5)*(6.283185307/4096.0);
    vec3 d=vec3(cos(a),0.0,sin(a));
    vec4 f=lookup_ring(d);
    vec3 shift=vec3(-d.z*f.z,f.x,d.x*f.z);
    vec3 point=d*sqrt(1.0-f.y*f.y);
    point.y=f.y;
    float raw=gap(point,vec3(0)), warped=gap(point,shift), bias=2.0*f.w;
    vec3 edge=vec3(0,0.005,0);
    float band=0.5*(abs(gap(normalize(point-edge),shift)-bias)+abs(gap(normalize(point+edge),shift)-bias));
    dst[i]=255.0*abs(vec4(raw,warped,warped-bias,band));
}
