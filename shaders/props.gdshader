shader_type spatial;
// Shared material for everything built by MeshKit. Vertex colour carries the paint, vertex alpha the
// roughness, and world-aligned noise breaks up flat faces so stone and timber do not look like plastic.
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://shaders/props.gdshaderinc"
