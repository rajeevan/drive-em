package com.littledrivers.game

import android.app.Activity
import android.opengl.GLSurfaceView
import android.os.Bundle
import android.view.KeyEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.FrameLayout

class MainActivity : Activity() {
    private lateinit var glView: GLSurfaceView
    private lateinit var sounds: Sounds
    private lateinit var settings: Settings
    private lateinit var settingsPanel: SettingsPanel
    private val input = GameInput()
    private val state = GameState()

    // keyboard / gamepad state (handy on emulators and for tablets with a keyboard)
    private var kLeft = false; private var kRight = false; private var kUp = false; private var kDown = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        settings = Settings(this)
        sounds = Sounds(this, settings)

        glView = GLSurfaceView(this).apply {
            setEGLContextClientVersion(3)
            setEGLConfigChooser(8, 8, 8, 8, 16, 0)
            preserveEGLContextOnPause = true
            setRenderer(GameRenderer(input, state, sounds, settings))
            renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
        }
        settingsPanel = SettingsPanel(this, settings) { hideSystemBars() }
        val pad = ControlPadView(this, input, state, settings).apply {
            onHorn = { sounds.horn() }
            onSettings = {
                input.steer = 0f; input.throttle = 0f
                settingsPanel.open()
            }
        }

        setContentView(FrameLayout(this).apply {
            addView(glView)
            addView(pad)
            addView(settingsPanel)
        })
        hideSystemBars()
    }

    private fun hideSystemBars() {
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.let {
                it.hide(WindowInsets.Type.systemBars())
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                or View.SYSTEM_UI_FLAG_FULLSCREEN or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars()
    }

    override fun onResume() {
        super.onResume()
        glView.onResume()
        sounds.resume()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (settingsPanel.isOpen) settingsPanel.close() else super.onBackPressed()
    }

    override fun onPause() {
        input.steer = 0f; input.throttle = 0f
        glView.onPause()
        sounds.pause()
        super.onPause()
    }

    override fun onDestroy() {
        sounds.release()
        super.onDestroy()
    }

    private fun applyKeys() {
        input.steer = (if (kRight) 1f else 0f) - (if (kLeft) 1f else 0f)
        input.throttle = (if (kUp) 1f else 0f) - (if (kDown) 1f else 0f)
    }

    private fun setKey(code: Int, down: Boolean): Boolean {
        if (settingsPanel.isOpen) return false
        when (code) {
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_A -> kLeft = down
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_D -> kRight = down
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_W, KeyEvent.KEYCODE_BUTTON_R2 -> kUp = down
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_S, KeyEvent.KEYCODE_BUTTON_L2 -> kDown = down
            KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_H, KeyEvent.KEYCODE_BUTTON_A -> {
                if (down) sounds.horn(); return true
            }
            else -> return false
        }
        applyKeys()
        return true
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean =
        (event.repeatCount == 0 && setKey(keyCode, true)) || (event.repeatCount > 0 && isGameKey(keyCode)) || super.onKeyDown(keyCode, event)

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean =
        setKey(keyCode, false) || super.onKeyUp(keyCode, event)

    private fun isGameKey(code: Int) = code in intArrayOf(
        KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN,
        KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_W, KeyEvent.KEYCODE_S,
    )
}
