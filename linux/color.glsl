// Same slots as grade_params and grade_program. Compile the 65^3 transform
// only when a grade changes, then sample that table for every frame.
layout(std430,binding=3) readonly buffer Colors { vec4 table[]; };
float max3(float a,float b,float c) { return max(a,max(b,c)); }
float min3(float a,float b,float c) { return min(a,min(b,c)); }
vec3 plane(uint i,uint n,vec3 f) {
    return mix(mix(table[i].xyz,table[i+1].xyz,f.x),mix(table[i+n].xyz,table[i+n+1].xyz,f.x),f.y);
}
vec3 transform(vec3 rgb) {
    uint n=uint(p[20].w);
    if (n>1) {
        vec3 pos=clamp((rgb-p[21].xyz)*p[22].xyz,0.0,float(n-1));
        uvec3 cell=min(uvec3(pos),uvec3(n-2));
        vec3 frac=pos-vec3(cell);
        uint i=cell.x+n*(cell.y+n*cell.z);
        rgb=mix(rgb,mix(plane(i,n,frac),plane(i+n*n,n,frac),frac.z),p[20].z);
    }
    if (p[18].w!=0.0) {
        vec3 linear=p[18].w==2.0?
            mix(pow(max((rgb+0.055)/1.055,0.0),vec3(2.4)),rgb/12.92,lessThanEqual(rgb,vec3(0.04045))):
            mix(pow(max((rgb+0.099)/1.099,0.0),vec3(1.0/0.45)),rgb/4.5,lessThan(rgb,vec3(0.081)));
        rgb=linear*p[17].xyz;
    }
    #ifdef BUILD_GRADE
    float peak=max3(rgb.x,rgb.y,rgb.z);
    float knee=1.0-p[23].z;
    if(p[23].z>0.0 && peak>knee) {
        float excess=peak-knee;
        rgb*=(knee+excess/(1.0+excess/p[23].z))/peak;
    }
    #endif
    if(p[18].w!=0.0) {
        rgb=mix(1.099*pow(max(rgb,0.0),vec3(0.45))-0.099,4.5*rgb,lessThan(rgb,vec3(0.018)));
    } else { rgb*=p[17].xyz; }
    rgb=(rgb-0.45)*p[17].w+0.45;
    float y=saturate(dot(rgb,vec3(0.2126,0.7152,0.0722))), z=1.0-y;
    float l=y+y*z*(z*p[18].y+y*p[18].z)+p[19].x*z*z*z+p[19].y*y*y*y;
    float sat=p[18].x*(1.0+p[19].w*(1.0-saturate(max3(rgb.x,rgb.y,rgb.z)-min3(rgb.x,rgb.y,rgb.z))));
    vec3 v=rgb-y, axis=vec3(0.57735026);
    vec3 chroma=v*p[20].y+cross(axis,v)*p[20].x+axis*dot(axis,v)*(1.0-p[20].y);
    vec3 graded=saturate(chroma*sat+l);
    return p[19].z==1.0?graded:pow(graded,vec3(p[19].z));
}
#ifdef BUILD_GRADE
vec3 mixer(vec3 rgb) {
    float hi=max3(rgb.x,rgb.y,rgb.z),span=hi-min3(rgb.x,rgb.y,rgb.z);
    if(span<1e-6) return rgb;
    float h=hi==rgb.x?6.0+(rgb.y-rgb.z)/span:
            hi==rgb.y?2.0+(rgb.z-rgb.x)/span:4.0+(rgb.x-rgb.y)/span;
    uint i=uint(h)%6;
    vec3 control=mix(p[25+i].xyz,p[25+(i+1)%6].xyz,smoothstep(0.0,1.0,fract(h)));
    vec3 weights=vec3(0.2126,0.7152,0.0722),axis=vec3(0.57735026);
    float y=dot(rgb,weights),c=cos(control.x);
    vec3 d=rgb-y;
    vec3 v=d*c+cross(axis,d)*sin(control.x)+axis*dot(axis,d)*(1.0-c);
    return y+span*control.z+(v-dot(v,weights))*(1.0+control.y);
}
vec3 profile_color(vec3 rgb) {
    vec3 weights=vec3(0.2126,0.7152,0.0722);
    if(p[23].w>0.0) rgb=mixer(rgb);
    float y=saturate(dot(rgb,weights));
    vec3 tint=vec3(1.0,-0.16,-1.0);
    vec3 look=rgb;
    switch(uint(p[23].x)) {
        case 1: look=y+(rgb-y)*1.14+(0.22*(y-0.5)-tint*0.09)*y*(1.0-y); break;
        case 2: look=(rgb-0.5)*0.92+0.51+tint*0.14*y*(1.0-y); break;
        case 3: look=vec3(y); break;
    }
    rgb=mix(rgb,look,p[23].y)+tint*mix(p[24].x,p[24].y,y)*y*(1.0-y);
    y=saturate(dot(rgb,weights));
    vec3 d=rgb-y;
    float k=min((1.0-y)/max(max3(d.x,d.y,d.z),1e-7),y/max(-min3(d.x,d.y,d.z),1e-7));
    return saturate(y+d*min(k,1.0));
}
layout(local_size_x=128) in;
layout(std430,binding=1) writeonly buffer Grade { vec4 gradedTable[]; };
void main() {
    uint i=gl_GlobalInvocationID.x;
    if (i>=274625u) return;
    vec3 rgb=vec3(i%65u,(i/65u)%65u,i/4225u)*(1.0/64.0);
    gradedTable[i]=vec4(profile_color(transform(rgb)),1.0);
}
#else
vec3 grade(vec3 rgb) {
    if (sequence && p[0].w>0.0 && p[2].w==5.0) return saturate(rgb);
    if (!compiled) return transform(rgb);
    vec3 pos=saturate(rgb)*64.0;
    uvec3 cell=min(uvec3(pos),uvec3(63));
    vec3 f=pos-vec3(cell);
    uint i=cell.x+65*cell.y+4225*cell.z;
    return mix(plane(i,65,f),plane(i+4225,65,f),f.z);
}
#endif
