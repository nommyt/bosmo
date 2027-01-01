#version 430 core
layout(std430,binding=2) readonly buffer Params { vec4 p[]; };
uniform bool compiled, sequence, flow;
#define saturate(x) clamp(x,0.0,1.0)
