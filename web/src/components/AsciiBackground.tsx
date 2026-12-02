import { useEffect, useRef } from 'react'

const CHARACTERS = ' .,:;irsXA253hMHGS#9B&@'

interface Point {
  x: number
  y: number
  active: boolean
}

function clamp(value: number, min: number, max: number) {
  return Math.min(max, Math.max(min, value))
}

/**
 * A quiet, cursor-reactive ASCII field for the app backdrop. It stays in a
 * canvas so the character grid remains inexpensive even on narrow screens,
 * while the pointer creates a soft wake through the moving light field.
 */
export default function AsciiBackground() {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)

  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return
    const context = canvas.getContext('2d')
    if (!context) return
    const renderCanvas: HTMLCanvasElement = canvas
    const renderContext: CanvasRenderingContext2D = context

    let width = 0
    let height = 0
    let columns = 0
    let rows = 0
    let cellWidth = 0
    let cellHeight = 0
    let fontSize = 0
    let animationFrame = 0
    let animationRunning = false
    let disposed = false
    let startTime = performance.now()

    const pointer: Point = { x: 0, y: 0, active: false }
    const target: Point = { x: 0, y: 0, active: false }
    const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches

    function resize() {
      width = window.innerWidth
      height = window.innerHeight
      fontSize = width < 600 ? 10 : 13
      cellWidth = fontSize * 0.62
      cellHeight = fontSize * 1.14
      columns = Math.ceil(width / cellWidth) + 1
      rows = Math.ceil(height / cellHeight) + 1

      const pixelRatio = Math.min(window.devicePixelRatio || 1, 1.5)
      renderCanvas.width = Math.ceil(width * pixelRatio)
      renderCanvas.height = Math.ceil(height * pixelRatio)
      renderCanvas.style.width = `${width}px`
      renderCanvas.style.height = `${height}px`
      renderContext.setTransform(pixelRatio, 0, 0, pixelRatio, 0, 0)
      renderContext.font = `${fontSize}px "SFMono-Regular", "Cascadia Code", "Roboto Mono", Consolas, monospace`
      renderContext.textAlign = 'center'
      renderContext.textBaseline = 'middle'

      if (!pointer.active) {
        pointer.x = width / 2
        pointer.y = height / 2
      }
      if (!target.active) {
        target.x = width / 2
        target.y = height / 2
      }
    }

    function draw(now: number) {
      if (disposed) return

      const elapsed = reducedMotion ? 0 : (now - startTime) / 1000
      pointer.x += (target.x - pointer.x) * 0.075
      pointer.y += (target.y - pointer.y) * 0.075
      pointer.active = target.active

      renderContext.clearRect(0, 0, width, height)
      renderContext.fillStyle = '#050806'
      renderContext.fillRect(0, 0, width, height)

      for (let row = 0; row < rows; row++) {
        const y = (row + 0.5) * cellHeight
        const normalizedY = y / height

        for (let column = 0; column < columns; column++) {
          const x = (column + 0.5) * cellWidth
          const normalizedX = x / width
          const flow = Math.sin(normalizedX * 12.5 - elapsed * 0.56 + Math.sin(normalizedY * 7 + elapsed * 0.22) * 1.6)
          const crossFlow = Math.cos(normalizedY * 17 - elapsed * 0.31 + normalizedX * 4.5)
          const grain = Math.sin((normalizedX + normalizedY) * 34 + elapsed * 0.18)
          let value = 0.29 + flow * 0.19 + crossFlow * 0.12 + grain * 0.06

          // Soft lightening around the pointer: a gentle falloff that fades
          // out a few hundred pixels out, without changing character density.
          let lighten = 0
          if (pointer.active) {
            const distanceX = (x - pointer.x) / width
            const distanceY = (y - pointer.y) / height
            const distance = Math.sqrt(distanceX * distanceX + distanceY * distanceY)
            lighten = Math.max(0, 1 - distance / 0.3) * 0.35
          }

          value = clamp(value, 0, 1)
          const character = CHARACTERS[Math.floor(value * (CHARACTERS.length - 1))]
          if (character === ' ') continue

          const brightness = Math.round(132 + value * 100 + lighten * 140)
          const alpha = 0.12 + value * 0.34 + lighten * 0.22
          renderContext.fillStyle = `rgba(${Math.round(brightness * 0.62)}, ${brightness}, ${Math.round(brightness * 0.66)}, ${alpha})`
          renderContext.fillText(character, x, y)
        }
      }

      if (!reducedMotion) animationFrame = requestAnimationFrame(draw)
    }

    function start() {
      if (animationRunning || disposed) return
      animationRunning = true
      startTime = performance.now()
      animationFrame = requestAnimationFrame(draw)
    }

    function stop() {
      animationRunning = false
      cancelAnimationFrame(animationFrame)
    }

    function onPointerMove(event: PointerEvent) {
      target.x = event.clientX
      target.y = event.clientY
      target.active = true
    }

    function onWindowBlur() {
      target.active = false
    }

    function onVisibilityChange() {
      if (document.hidden) stop()
      else start()
    }

    resize()
    window.addEventListener('resize', resize)
    window.addEventListener('pointermove', onPointerMove)
    window.addEventListener('blur', onWindowBlur)
    document.addEventListener('visibilitychange', onVisibilityChange)

    if (reducedMotion) draw(performance.now())
    else start()

    return () => {
      disposed = true
      stop()
      window.removeEventListener('resize', resize)
      window.removeEventListener('pointermove', onPointerMove)
      window.removeEventListener('blur', onWindowBlur)
      document.removeEventListener('visibilitychange', onVisibilityChange)
    }
  }, [])

  return (
    <div className="ascii-layer" aria-hidden="true">
      <canvas ref={canvasRef} className="ascii-canvas" />
      <div className="ascii-vignette" />
    </div>
  )
}
