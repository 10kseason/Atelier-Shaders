out vec2 uv;
flat out vec3 sun, L, direct, ambient;
void main() {
    gl_Position = ftransform();
    uv = gl_MultiTexCoord0.xy;
    sun = sunDirection(); L = lightDirection();
    direct = directColor(sun.y); ambient = ambientColor(sun.y);
}
