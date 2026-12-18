package com.littledrivers.game

import android.opengl.GLES30
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** A static vertex buffer drawn as a triangle list. */
class GlMesh(vertices: FloatArray) {
    private val vbo: Int
    private val vao: Int
    val vertexCount = vertices.size / MeshBuilder.FLOATS_PER_VERTEX

    init {
        val buf = ByteBuffer.allocateDirect(vertices.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        buf.put(vertices).position(0)
        val ids = IntArray(1)
        GLES30.glGenVertexArrays(1, ids, 0); vao = ids[0]
        GLES30.glGenBuffers(1, ids, 0); vbo = ids[0]
        GLES30.glBindVertexArray(vao)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, vbo)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, vertices.size * 4, buf, GLES30.GL_STATIC_DRAW)
        val stride = MeshBuilder.FLOATS_PER_VERTEX * 4
        GLES30.glEnableVertexAttribArray(Shader.A_POS)
        GLES30.glVertexAttribPointer(Shader.A_POS, 3, GLES30.GL_FLOAT, false, stride, 0)
        GLES30.glEnableVertexAttribArray(Shader.A_NORMAL)
        GLES30.glVertexAttribPointer(Shader.A_NORMAL, 3, GLES30.GL_FLOAT, false, stride, 12)
        GLES30.glEnableVertexAttribArray(Shader.A_COLOR)
        GLES30.glVertexAttribPointer(Shader.A_COLOR, 3, GLES30.GL_FLOAT, false, stride, 24)
        GLES30.glBindVertexArray(0)
    }

    fun release() {
        GLES30.glDeleteBuffers(1, intArrayOf(vbo), 0)
        GLES30.glDeleteVertexArrays(1, intArrayOf(vao), 0)
    }

    fun draw() {
        if (vertexCount == 0) return
        GLES30.glBindVertexArray(vao)
        GLES30.glDrawArrays(GLES30.GL_TRIANGLES, 0, vertexCount)
        GLES30.glBindVertexArray(0)
    }
}

/** Flat-shaded, vertex-coloured shader with sun light, fog and a tint (used for flashing). */
class Shader {
    private val program: Int
    private val uMvp: Int
    private val uModel: Int
    private val uCam: Int
    private val uFog: Int
    private val uTint: Int
    private val uEmissive: Int
    private val uMul: Int
    private val uShine: Int
    private val uAlpha: Int

    init {
        val vs = compile(GLES30.GL_VERTEX_SHADER, VERT)
        val fs = compile(GLES30.GL_FRAGMENT_SHADER, FRAG)
        program = GLES30.glCreateProgram()
        GLES30.glAttachShader(program, vs)
        GLES30.glAttachShader(program, fs)
        GLES30.glBindAttribLocation(program, A_POS, "aPos")
        GLES30.glBindAttribLocation(program, A_NORMAL, "aNormal")
        GLES30.glBindAttribLocation(program, A_COLOR, "aColor")
        GLES30.glLinkProgram(program)
        val ok = IntArray(1)
        GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, ok, 0)
        if (ok[0] == 0) throw RuntimeException("Link failed: " + GLES30.glGetProgramInfoLog(program))
        uMvp = GLES30.glGetUniformLocation(program, "uMvp")
        uModel = GLES30.glGetUniformLocation(program, "uModel")
        uCam = GLES30.glGetUniformLocation(program, "uCam")
        uFog = GLES30.glGetUniformLocation(program, "uFog")
        uTint = GLES30.glGetUniformLocation(program, "uTint")
        uEmissive = GLES30.glGetUniformLocation(program, "uEmissive")
        uMul = GLES30.glGetUniformLocation(program, "uMul")
        uShine = GLES30.glGetUniformLocation(program, "uShine")
        uAlpha = GLES30.glGetUniformLocation(program, "uAlpha")
    }

    fun use(camX: Float, camY: Float, camZ: Float, fog: Rgb) {
        GLES30.glUseProgram(program)
        GLES30.glUniform3f(uCam, camX, camY, camZ)
        GLES30.glUniform3f(uFog, fog.r, fog.g, fog.b)
    }

    fun setTransform(mvp: FloatArray, model: FloatArray, tint: Float = 0f, emissive: Float = 0f, mul: Rgb = WHITE, shine: Float = 0f, alpha: Float = 1f) {
        GLES30.glUniform1f(uAlpha, alpha)
        GLES30.glUniform1f(uShine, shine)
        GLES30.glUniform3f(uMul, mul.r, mul.g, mul.b)
        GLES30.glUniformMatrix4fv(uMvp, 1, false, mvp, 0)
        GLES30.glUniformMatrix4fv(uModel, 1, false, model, 0)
        GLES30.glUniform1f(uTint, tint)
        GLES30.glUniform1f(uEmissive, emissive)
    }

    private fun compile(type: Int, src: String): Int {
        val s = GLES30.glCreateShader(type)
        GLES30.glShaderSource(s, src)
        GLES30.glCompileShader(s)
        val ok = IntArray(1)
        GLES30.glGetShaderiv(s, GLES30.GL_COMPILE_STATUS, ok, 0)
        if (ok[0] == 0) throw RuntimeException("Shader compile failed: " + GLES30.glGetShaderInfoLog(s))
        return s
    }

    companion object {
        val WHITE = Rgb(1f, 1f, 1f)
        const val A_POS = 0
        const val A_NORMAL = 1
        const val A_COLOR = 2

        private const val VERT = """#version 300 es
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in vec3 aColor;
uniform mat4 uMvp;
uniform mat4 uModel;
out vec3 vColor;
out vec3 vNormal;
out vec3 vWorld;
void main() {
    vec4 world = uModel * vec4(aPos, 1.0);
    vNormal = mat3(uModel) * aNormal;
    vColor = aColor;
    vWorld = world.xyz;
    gl_Position = uMvp * vec4(aPos, 1.0);
}
"""

        private const val FRAG = """#version 300 es
precision highp float;
in vec3 vColor;
in vec3 vNormal;
in vec3 vWorld;
uniform vec3 uCam;
uniform vec3 uFog;
uniform float uTint;
uniform float uEmissive;
uniform vec3 uMul;
uniform float uShine;
uniform float uAlpha;
out vec4 fragColor;
void main() {
    vec3 n = normalize(vNormal);
    vec3 sun = normalize(vec3(0.45, 1.0, 0.3));
    float light = 0.55 + 0.5 * max(dot(n, sun), 0.0);
    light = mix(light, 1.0, uEmissive);
    vec3 c = vColor * uMul * light;
    if (uShine > 0.0) {
        // glossy paint: a sun highlight plus a soft sky reflection on upward faces
        vec3 v = normalize(uCam - vWorld);
        float spec = pow(max(dot(reflect(-sun, n), v), 0.0), 28.0);
        float rim = pow(1.0 - max(dot(n, v), 0.0), 3.0) * max(n.y, 0.0);
        c += uShine * (spec * 0.55 + rim * 0.25) * vec3(1.0);
    }
    c = mix(c, vec3(1.0), uTint);
    // fog per pixel: roads are single long triangles, so per-vertex fog would smear
    float fog = clamp((distance(vWorld, uCam) - 120.0) / 230.0, 0.0, 1.0);
    fragColor = vec4(mix(c, uFog, fog), uAlpha);
}
"""
    }
}
