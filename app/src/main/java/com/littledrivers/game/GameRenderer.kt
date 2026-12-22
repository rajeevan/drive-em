package com.littledrivers.game

import android.opengl.GLES30
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import java.util.Random
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

/** Runs the game loop and draws the world on the GL thread. */
class GameRenderer(
    private val input: GameInput,
    private val state: GameState,
    private val sounds: Sounds,
    private val settings: Settings,
) : GLSurfaceView.Renderer {

    private val world = World()
    private val car = Car()
    private val rnd = Random()

    private lateinit var shader: Shader
    private lateinit var worldMesh: GlMesh
    private lateinit var carMesh: GlMesh
    private lateinit var wheelMesh: GlMesh
    private lateinit var shadowMesh: GlMesh
    private lateinit var starMesh: GlMesh
    private lateinit var cubeMesh: GlMesh
    private lateinit var brakeMesh: GlMesh
    private lateinit var reverseMesh: GlMesh
    private lateinit var glowMesh: GlMesh

    private val proj = FloatArray(16)
    private val view = FloatArray(16)
    private val vp = FloatArray(16)
    private val model = FloatArray(16)
    private val mvp = FloatArray(16)
    private val tmp = FloatArray(16)

    private var lastNanos = 0L
    private var frameDt = 0f
    private var time = 0f
    private var camHeading = 0f
    private var camX = 0f; private var camY = 0f; private var camZ = 0f
    private var collected = 0
    private var combo = 0
    private var lastStarTime = -10f
    private var respawnAt = -1f
    private var engineTimer = 0f
    private var reverseBeepTimer = 0f
    private val gearbox = Gearbox()

    // confetti / sparkle particles
    private val maxParticles = 160
    private val px = FloatArray(maxParticles); private val py = FloatArray(maxParticles); private val pz = FloatArray(maxParticles)
    private val vx = FloatArray(maxParticles); private val vy = FloatArray(maxParticles); private val vz = FloatArray(maxParticles)
    private val life = FloatArray(maxParticles)
    private val pcol = arrayOfNulls<Rgb>(maxParticles)
    private val confetti = intArrayOf(0xFFD60A, 0xFF006E, 0x3A86FF, 0x2DC653, 0xFB5607, 0xFFFFFF).map { Rgb.hex(it) }

    // tyre smoke puffs (drawn see-through)
    private val maxSmoke = 120
    private val smX = FloatArray(maxSmoke); private val smY = FloatArray(maxSmoke); private val smZ = FloatArray(maxSmoke)
    private val sLife = FloatArray(maxSmoke)
    private var smokeNext = 0
    private var smokeTimer = 0f
    private var driftSoundTimer = 0f
    private lateinit var puffMesh: GlMesh

    private fun puff(x: Float, y: Float, z: Float) {
        val i = smokeNext; smokeNext = (smokeNext + 1) % maxSmoke
        smX[i] = x + (rnd.nextFloat() - 0.5f) * 0.4f; smY[i] = y; smZ[i] = z + (rnd.nextFloat() - 0.5f) * 0.4f
        sLife[i] = SMOKE_LIFE
    }

    private val sky = Rgb.hex(0x9ED8FF)

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES30.glClearColor(sky.r, sky.g, sky.b, 1f)
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDisable(GLES30.GL_CULL_FACE)
        shader = Shader()
        worldMesh = GlMesh(world.staticMesh.toArray())
        buildCarMeshes()
        starMesh = GlMesh(buildStar())
        glowMesh = GlMesh(CarModel.buildGlow())
        puffMesh = GlMesh(MeshBuilder().apply { smoothBall(0f, 0f, 0f, 1f, 1f, 1f, 10, 6, Rgb(1f, 1f, 1f)) }.toArray())
        cubeMesh = GlMesh(MeshBuilder().apply { boxC(0f, 0f, 0f, 0.5f, 0.5f, 0.5f, Rgb(1f, 1f, 1f), true) }.toArray())
        camHeading = car.heading
        publishStars()
        lastNanos = System.nanoTime()
    }

    private var builtCarVersion = -1
    private lateinit var carShape: CarShape
    private lateinit var wheelPos: Array<FloatArray>

    /** (Re)builds the car for the shape and colour chosen in settings. GL thread only. */
    private fun buildCarMeshes() {
        builtCarVersion = settings.carVersion
        carShape = settings.carShape
        if (::carMesh.isInitialized) listOf(carMesh, wheelMesh, shadowMesh, brakeMesh, reverseMesh).forEach { it.release() }
        carMesh = GlMesh(CarModel.buildBody(carShape, Rgb.hex(settings.carColour)))
        wheelMesh = GlMesh(CarModel.buildWheel(carShape))
        shadowMesh = GlMesh(CarModel.buildShadow(carShape))
        brakeMesh = GlMesh(CarModel.buildBrakeLamps(carShape))
        reverseMesh = GlMesh(CarModel.buildReverseLamps(carShape))
        wheelPos = CarModel.wheels(carShape)
        car.wheelR = carShape.wheelR
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        GLES30.glViewport(0, 0, width, height)
        Matrix.perspectiveM(proj, 0, 50f, width.toFloat() / height.coerceAtLeast(1), 1f, 600f)
    }

    override fun onDrawFrame(gl: GL10?) {
        val now = System.nanoTime()
        val dt = ((now - lastNanos) / 1e9f).coerceIn(0f, 0.05f)
        lastNanos = now
        update(dt)
        frameDt = dt
        draw()
    }

    // ------------------------------------------------------------------ game logic
    private fun update(dt: Float) {
        time += dt
        val bump = car.update(dt, input, world)
        if (bump > 0f) {
            sounds.boing(bump)
            burst(car.x, 1.5f, car.z, 8, listOf(Rgb(1f, 1f, 1f)), 4f)
        }

        // stars
        for (s in world.stars) {
            if (s.collected) continue
            val dx = s.x - car.x; val dz = s.z - car.z
            if (dx * dx + dz * dz < STAR_PICKUP * STAR_PICKUP) {
                s.collected = true
                s.collectedAt = time
                collected++
                combo = if (time - lastStarTime < 6f) combo + 1 else 0
                lastStarTime = time
                sounds.star(combo)
                burst(s.x, 2.2f, s.z, 24, confetti, 9f)
                state.starsCollected = collected
                state.lastStarMillis = System.currentTimeMillis()
                val left = world.stars.count { !it.collected }
                state.starsLeft = left
                if (left == 0) {
                    sounds.jingle()
                    state.starsLeft = World.STAR_COUNT // shows "ALL STARS!"
                    state.celebrateMillis = System.currentTimeMillis()
                    burst(car.x, 2f, car.z, 60, confetti, 14f)
                    respawnAt = time + 2.5f
                } else if (collected % 10 == 0) {
                    sounds.jingle()
                    state.celebrateMillis = System.currentTimeMillis()
                    burst(car.x, 2f, car.z, 40, confetti, 12f)
                }
                publishStars()
            }
        }
        if (respawnAt > 0f && time > respawnAt) {
            respawnAt = -1f
            world.respawnStars()
            state.starsLeft = world.stars.size
            publishStars()
        }

        // light pools on the ground behind the car
        if (car.braking || car.reversing) {
            Matrix.setIdentityM(model, 0)
            Matrix.translateM(model, 0, car.x, 0f, car.z)
            Matrix.rotateM(model, 0, Math.toDegrees(car.heading.toDouble()).toFloat(), 0f, 1f, 0f)
            Matrix.translateM(model, 0, 0f, 0f, carShape.lenRear - 0.9f)
            GLES30.glEnable(GLES30.GL_BLEND)
            GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE)
            GLES30.glDepthMask(false)
            if (car.braking) drawMesh(glowMesh, emissive = 1f, mul = Rgb(1f, 0.15f, 0.1f), alpha = 0.45f)
            if (car.reversing) drawMesh(glowMesh, emissive = 1f, mul = Rgb(1f, 1f, 0.9f), alpha = 0.35f)
            GLES30.glDepthMask(true)
            GLES30.glDisable(GLES30.GL_BLEND)
        }

        // tyre smoke: soft grey puffs that grow and fade
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE_MINUS_SRC_ALPHA)
        GLES30.glDepthMask(false)
        for (i in 0 until maxSmoke) {
            if (sLife[i] <= 0f) continue
            val t = 1f - sLife[i] / SMOKE_LIFE
            val r = 0.5f + t * 1.6f
            Matrix.setIdentityM(model, 0)
            Matrix.translateM(model, 0, smX[i], smY[i], smZ[i])
            Matrix.scaleM(model, 0, r, r * 0.8f, r)
            drawMesh(puffMesh, emissive = 0.6f, mul = Rgb(0.92f, 0.92f, 0.94f), alpha = 0.45f * (1f - t))
        }
        GLES30.glDepthMask(true)
        GLES30.glDisable(GLES30.GL_BLEND)

        // particles
        for (i in 0 until maxParticles) {
            if (life[i] <= 0f) continue
            life[i] -= dt
            vy[i] -= 18f * dt
            px[i] += vx[i] * dt; py[i] += vy[i] * dt; pz[i] += vz[i] * dt
            if (py[i] < 0.1f) { py[i] = 0.1f; vy[i] = -vy[i] * 0.4f; vx[i] *= 0.7f; vz[i] *= 0.7f }
        }

        // drifting: smoke from the rear tyres and a squeal
        if (car.drifting && abs(car.driftAngle) > 0.05f) {
            smokeTimer -= dt
            if (smokeTimer <= 0f) {
                smokeTimer = 0.035f
                val ch = cos(car.heading); val shh = sin(car.heading)
                for (w in 2..3) { // rear wheels, car space -> world
                    val p = wheelPos[w]
                    puff(car.x + p[0] * ch + p[2] * shh, 0.4f, car.z - p[0] * shh + p[2] * ch)
                }
            }
            driftSoundTimer -= dt
            if (driftSoundTimer <= 0f) { sounds.brakeSqueal(); driftSoundTimer = 0.42f }
        } else driftSoundTimer = 0f
        for (i in 0 until maxSmoke) if (sLife[i] > 0f) { sLife[i] -= dt; smY[i] += dt * 0.8f }

        // brakes, gears and reversing beeps
        if (car.brakeSqueal) sounds.brakeSqueal()
        if (car.gearChanged && car.reversing) reverseBeepTimer = 0f
        if (car.reversing && (car.speed < -0.1f || input.throttle < -0.1f)) {
            reverseBeepTimer -= dt
            if (reverseBeepTimer <= 0f) { sounds.reverseBeep(); reverseBeepTimer = 0.75f }
        }

        // engine: a pretend four-speed gearbox so you can hear it change gear
        gearbox.update(dt, car.speed, Car.MAX_SPEED * car.boostFactor, input.throttle, car.reversing, car.braking)
        car.accelScale = gearbox.accelFactor
        engineTimer -= dt
        if (engineTimer <= 0f) {
            engineTimer = 0.02f
            sounds.engine(gearbox.rpm, gearbox.load)
        }

        state.carX = car.x; state.carZ = car.z; state.heading = car.heading
        state.speed01 = abs(car.speed) / Car.MAX_SPEED
        state.gearLabel = if (car.reversing) "R" else "${gearbox.gear + 1}"
        state.boosting = car.boostTime > 0f
    }

    private fun publishStars() {
        val list = world.stars.filter { !it.collected }
        val arr = FloatArray(list.size * 2)
        list.forEachIndexed { i, s -> arr[i * 2] = s.x; arr[i * 2 + 1] = s.z }
        state.starPositions = arr
        state.starsLeft = list.size
    }

    private fun burst(x: Float, y: Float, z: Float, count: Int, colors: List<Rgb>, power: Float) {
        var made = 0
        for (i in 0 until maxParticles) {
            if (made >= count) break
            if (life[i] > 0f) continue
            val a = rnd.nextFloat() * 6.2832f
            val sp = power * (0.4f + rnd.nextFloat() * 0.6f)
            px[i] = x; py[i] = y; pz[i] = z
            vx[i] = cos(a) * sp * 0.6f; vz[i] = sin(a) * sp * 0.6f; vy[i] = sp * (0.6f + rnd.nextFloat() * 0.6f)
            life[i] = 0.9f + rnd.nextFloat() * 0.8f
            pcol[i] = colors[rnd.nextInt(colors.size)]
            made++
        }
    }

    // ------------------------------------------------------------------ drawing
    private fun draw() {
        if (settings.carVersion != builtCarVersion) buildCarMeshes()
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)
        updateCamera()
        shader.use(camX, camY, camZ, sky)

        // world
        Matrix.setIdentityM(model, 0)
        drawMesh(worldMesh)

        // stars: spin, bob, and pop when collected
        for (s in world.stars) {
            var scale = 1f
            if (s.collected) {
                val t = time - s.collectedAt
                if (t > 0.35f) continue
                scale = 1f + t * 4f
            }
            Matrix.setIdentityM(model, 0)
            Matrix.translateM(model, 0, s.x, 2.4f + 0.4f * sin(time * 3f + s.x), s.z)
            Matrix.rotateM(model, 0, Math.toDegrees((time * 2.2f + s.z).toDouble()).toFloat(), 0f, 1f, 0f)
            Matrix.scaleM(model, 0, scale, scale, scale)
            drawMesh(starMesh, emissive = 0.45f, tint = if (s.collected) 0.5f else 0f)
        }

        // car
        val w = car.wobble * sin(time * 28f)
        val sx = 1f - 0.1f * w; val sy = 1f + 0.18f * w
        Matrix.setIdentityM(model, 0)
        Matrix.translateM(model, 0, car.x, 0f, car.z)
        Matrix.rotateM(model, 0, Math.toDegrees(car.heading.toDouble()).toFloat(), 0f, 1f, 0f)
        drawMesh(shadowMesh)
        Matrix.translateM(model, 0, 0f, car.hop, 0f)
        Matrix.scaleM(model, 0, sx, sy, sx)
        // gentle body roll in turns makes it feel bouncy
        Matrix.rotateM(model, 0, input.steer * (abs(car.speed) / Car.MAX_SPEED) * 4f, 0f, 0f, 1f)
        System.arraycopy(model, 0, tmp, 0, 16)
        drawOutline(carMesh, 0.055f)
        drawMesh(carMesh, shine = 1f)
        if (car.braking) drawMesh(brakeMesh, emissive = 1f, tint = 0.15f)
        if (car.reversing) drawMesh(reverseMesh, emissive = 1f)
        for ((i, p) in wheelPos.withIndex()) {
            System.arraycopy(tmp, 0, model, 0, 16)
            Matrix.translateM(model, 0, p[0], p[1], p[2])
            if (i < 2) Matrix.rotateM(model, 0, Math.toDegrees(car.steerAngle.toDouble()).toFloat(), 0f, 1f, 0f)
            Matrix.rotateM(model, 0, Math.toDegrees(car.wheelSpin.toDouble()).toFloat(), 1f, 0f, 0f)
            drawOutline(wheelMesh, 0.04f)
            drawMesh(wheelMesh, shine = 0.5f)
        }

        // light pools on the ground behind the car
        if (car.braking || car.reversing) {
            Matrix.setIdentityM(model, 0)
            Matrix.translateM(model, 0, car.x, 0f, car.z)
            Matrix.rotateM(model, 0, Math.toDegrees(car.heading.toDouble()).toFloat(), 0f, 1f, 0f)
            Matrix.translateM(model, 0, 0f, 0f, carShape.lenRear - 0.9f)
            GLES30.glEnable(GLES30.GL_BLEND)
            GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE)
            GLES30.glDepthMask(false)
            if (car.braking) drawMesh(glowMesh, emissive = 1f, mul = Rgb(1f, 0.15f, 0.1f), alpha = 0.45f)
            if (car.reversing) drawMesh(glowMesh, emissive = 1f, mul = Rgb(1f, 1f, 0.9f), alpha = 0.35f)
            GLES30.glDepthMask(true)
            GLES30.glDisable(GLES30.GL_BLEND)
        }

        // tyre smoke: soft grey puffs that grow and fade
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE_MINUS_SRC_ALPHA)
        GLES30.glDepthMask(false)
        for (i in 0 until maxSmoke) {
            if (sLife[i] <= 0f) continue
            val t = 1f - sLife[i] / SMOKE_LIFE
            val r = 0.5f + t * 1.6f
            Matrix.setIdentityM(model, 0)
            Matrix.translateM(model, 0, smX[i], smY[i], smZ[i])
            Matrix.scaleM(model, 0, r, r * 0.8f, r)
            drawMesh(puffMesh, emissive = 0.6f, mul = Rgb(0.92f, 0.92f, 0.94f), alpha = 0.45f * (1f - t))
        }
        GLES30.glDepthMask(true)
        GLES30.glDisable(GLES30.GL_BLEND)

        // particles
        for (i in 0 until maxParticles) {
            if (life[i] <= 0f) continue
            val s = 0.45f * life[i].coerceAtMost(1f)
            Matrix.setIdentityM(model, 0)
            Matrix.translateM(model, 0, px[i], py[i], pz[i])
            Matrix.rotateM(model, 0, life[i] * 400f, 0.3f, 1f, 0.5f)
            Matrix.scaleM(model, 0, s, s * 0.3f, s)
            drawMesh(cubeMesh, emissive = 0.6f, mul = pcol[i] ?: Shader.WHITE)
        }
    }

    /** Cartoon outline: the mesh pushed out a little, back faces only, in dark ink. */
    private fun drawOutline(mesh: GlMesh, width: Float) {
        GLES30.glEnable(GLES30.GL_CULL_FACE)
        GLES30.glCullFace(GLES30.GL_FRONT)
        drawMesh(mesh, emissive = 1f, mul = OUTLINE_INK, outline = width)
        GLES30.glDisable(GLES30.GL_CULL_FACE)
    }

    private fun drawMesh(mesh: GlMesh, emissive: Float = 0f, tint: Float = 0f, mul: Rgb = Shader.WHITE, shine: Float = 0f, alpha: Float = 1f, outline: Float = 0f) {
        Matrix.multiplyMM(mvp, 0, vp, 0, model, 0)
        shader.setTransform(mvp, model, tint, emissive, mul, shine, alpha, outline)
        mesh.draw()
    }

    /** High, slightly-behind view that turns with the car (smoothed so it never jerks). */
    private fun updateCamera() {
        var d = car.heading - camHeading
        while (d > Math.PI) d -= (2 * Math.PI).toFloat()
        while (d < -Math.PI) d += (2 * Math.PI).toFloat()
        camHeading += d * (frameDt * 3.5f).coerceAtMost(1f)
        val fx = sin(camHeading); val fz = cos(camHeading)
        val zoom = settings.zoom
        val back = (CAM_BACK + abs(car.speed) * 0.25f) * zoom
        val height = (CAM_HEIGHT + abs(car.speed) * 0.35f) * zoom
        camX = car.x - fx * back
        camZ = car.z - fz * back
        camY = height
        val lookX = car.x + fx * CAM_LOOK_AHEAD
        val lookZ = car.z + fz * CAM_LOOK_AHEAD
        Matrix.setLookAtM(view, 0, camX, camY, camZ, lookX, 0f, lookZ, 0f, 1f, 0f)
        Matrix.multiplyMM(vp, 0, proj, 0, view, 0)
    }

    private fun buildStar(): FloatArray {
        val m = MeshBuilder()
        val gold = Rgb.hex(0xFFD60A)
        val edge = Rgb.hex(0xFFB703)
        val outer = 1.6f; val inner = 0.7f; val t = 0.35f
        val pts = Array(10) { i ->
            val r = if (i % 2 == 0) outer else inner
            val a = Math.PI / 2 + i * Math.PI / 5
            floatArrayOf(r * cos(a).toFloat(), r * sin(a).toFloat())
        }
        for (i in 0 until 10) {
            val a = pts[i]; val b = pts[(i + 1) % 10]
            m.tri(0f, 0f, t, a[0], a[1], 0f, b[0], b[1], 0f, gold, 0f, 0f, -1f)
            m.tri(0f, 0f, -t, a[0], a[1], 0f, b[0], b[1], 0f, gold.shade(0.9f), 0f, 0f, 1f)
        }
        // a thin glowing ring on the ground below would need alpha; instead, a small white core
        m.ball(0f, 0f, 0f, 0.35f, 0.35f, 0.5f, 6, 4, edge)
        return m.toArray()
    }

    companion object {
        /** Camera tuning: height above ground, distance behind the car, and how far ahead it looks. */
        const val CAM_HEIGHT = 18f
        const val CAM_BACK = 10f
        const val CAM_LOOK_AHEAD = 6f
        const val STAR_PICKUP = 3.8f
        const val SMOKE_LIFE = 1.1f
        val OUTLINE_INK = Rgb(0.08f, 0.07f, 0.12f)
    }
}
