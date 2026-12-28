/* ==========================================================================
   Kairos Native-Grade WebGL 3D Cylindrical Page Curl & Twin-Ring Engine
   Direct 1:1 port of Kairos/Renderer/PageGeometry.swift & PaperFlipView.swift
   ========================================================================== */

export const DESIGN = {
  paperWidth: 340,
  paperHeight: 479.24,
  sceneWidth: 356,
  sceneHeight: 520,
  paperOriginX: 8,
  paperOriginY: 34,
  sheetHeight: 476,
  bindingTop: 32,
  bindingHeight: 52,
  wireOffsets: [-5.5, 4.5],
  holeY: 14.8,
  paperCorner: 22,
  ringCenters: [47, 96.2, 145.4, 194.6, 243.8, 293.0],
};

export const PageGeometry = (() => {
  const rows = 112;
  const columns = 24;
  const vertexCount = (rows + 1) * (columns + 1);
  const shadowCount = (columns + 1) * 2;
  const indices = new Uint16Array(rows * columns * 6);
  let ptr = 0;
  for (let row = 0; row < rows; row++) {
    for (let col = 0; col < columns; col++) {
      const a = row * (columns + 1) + col;
      const b = a + (columns + 1);
      indices[ptr++] = a;
      indices[ptr++] = b;
      indices[ptr++] = a + 1;
      indices[ptr++] = a + 1;
      indices[ptr++] = b;
      indices[ptr++] = b + 1;
    }
  }

  function smooth01(value) {
    const v = Math.min(1, Math.max(0, value));
    return v * v * (3 - 2 * v);
  }

  function resistantProgress(displacement, travel) {
    const u = Math.min(1, Math.max(0, displacement / Math.max(travel, 1)));
    return Math.min(0.92, Math.pow(u, 1.3) * 0.92);
  }

  function profile(s, radius) {
    if (s <= 0) return { y: s, z: 0, facing: 1 };
    const halfCirc = Math.PI * radius;
    if (s >= halfCirc) return { y: halfCirc - s, z: 2 * radius, facing: -1 };
    const angle = s / radius;
    const facing = Math.cos(angle);
    return { y: radius * Math.sin(angle), z: radius * (1 - facing), facing };
  }

  // Vertex stride: 7 floats [x, y, depth, u, v, facing, distanceToLip]
  function writeMesh(progress, bias, vertOut, shadowOut) {
    const center = DESIGN.sceneWidth / 2;
    const hinge = DESIGN.paperOriginY;
    const height = DESIGN.sheetHeight;
    const halfWidth = DESIGN.paperWidth / 2;
    const wave = Math.sin(Math.PI * progress);

    for (let column = 0; column <= columns; column++) {
      const u = column / columns;
      const side = 2 * u - 1;
      const offset = 0.064 * side * bias + 0.022 * (side * side - 0.5);
      const p = progress + wave * offset;
      const lift = Math.sin(Math.PI * p);
      const radius = 0.08 + 0.1 * lift;
      const start = 1 - (1 + Math.PI * 0.08) * p + 0.065 * lift * p * p;
      const anchor = profile(-start, radius);
      const tip = profile(1 - start, radius);
      const tipY = height * (tip.y - anchor.y - 0.075 * (tip.z - anchor.z));
      const clearance =
        (23 - 13 * smooth01((p - 0.63) / 0.2)) * (1 - smooth01((p - 0.86) / 0.14));
      let edge = 0;

      for (let row = 0; row <= rows; row++) {
        const v = row / rows;
        const point = profile(v - start, radius);
        const z = (point.z - anchor.z) * height;
        const y = (point.y - anchor.y) * height - 0.075 * z;
        if (y > edge) edge = y;
        const projected = y >= 0 ? y : -clearance * (1 - Math.exp(y / 24));
        const x = center + side * halfWidth * (1 + 0.00019 * z);

        const idx = (row * (columns + 1) + column) * 7;
        vertOut[idx] = x / center - 1;
        vertOut[idx + 1] = 1 - (2 * (hinge + projected)) / DESIGN.sceneHeight;
        // Map Metal depth [0..1] to WebGL NDC z [-1..1]
        const metalDepth = 0.95 - z / 400;
        vertOut[idx + 2] = metalDepth * 2 - 1;
        vertOut[idx + 3] = u;
        vertOut[idx + 4] = v;
        vertOut[idx + 5] = point.facing;
        vertOut[idx + 6] = tipY - y;
      }

      if (shadowOut) {
        for (let i = 0; i <= 1; i++) {
          const y = i === 0 ? edge : height;
          const idx = (column * 2 + i) * 7;
          shadowOut[idx] = (side * halfWidth) / center;
          shadowOut[idx + 1] = 1 - (2 * (hinge + y)) / DESIGN.sceneHeight;
          shadowOut[idx + 2] = 0.99 * 2 - 1;
          shadowOut[idx + 3] = u;
          shadowOut[idx + 4] = y / height;
          shadowOut[idx + 5] = y - edge;
          shadowOut[idx + 6] = 0;
        }
      }
    }
  }

  return { rows, columns, vertexCount, shadowCount, indices, resistantProgress, writeMesh };
})();

export const PageMotion = {
  duration(distance, cancelling, pending = 0) {
    const travel = Math.pow(Math.max(0, distance), 0.82);
    if (cancelling) return 0.22 + 0.53 * travel;
    const fullTurn = pending === 0 ? 1.08 : pending === 1 ? 0.78 : 0.58;
    return 0.18 + (fullTurn - 0.18) * travel;
  },
  follow(from, to, elapsed) {
    const dt = Math.min(1 / 30, Math.max(0, elapsed));
    const step = (to - from) * (1 - Math.exp(-dt / 0.036));
    const limit = 1.85 * dt;
    return from + Math.min(limit, Math.max(-limit, step));
  },
  fraction(time, initialSpeed = 0) {
    const t = Math.min(1, Math.max(0, time));
    const s = t * (1 - t);
    const ease = t * t * (3 - 2 * t) + 1.6 * s * s * (1 - 2 * t);
    return ease + Math.min(1.6, Math.max(0, initialSpeed)) * s * (1 - t) * (1 - t);
  },
};

const VERT_SRC = `
attribute vec3 a_pos;
attribute vec2 a_uv;
attribute float a_facing;
attribute float a_distToLip;
varying vec2 v_uv;
varying float v_facing;
varying float v_distToLip;
void main() {
  gl_Position = vec4(a_pos, 1.0);
  v_uv = a_uv;
  v_facing = a_facing;
  v_distToLip = a_distToLip;
}
`;

const SHADOW_FRAG_SRC = `
precision highp float;
varying vec2 v_uv;
varying float v_facing;
uniform vec4 u_params;
void main() {
  vec2 size = u_params.yz;
  vec2 corner = abs(v_uv - 0.5) * size - (0.5 * size - u_params.w);
  float mask = 1.0 - smoothstep(u_params.w - 1.0, u_params.w, length(max(corner, 0.0)));
  float lift = smoothstep(0.0, 0.21, u_params.x) * (1.0 - smoothstep(0.84, 1.0, u_params.x));
  float d = max(0.0, v_facing);
  float shadow = 0.19 * exp(-d / (4.0 + 9.0 * lift)) + 0.13 * exp(-d / 46.0);
  float a = shadow * mask * lift;
  gl_FragColor = vec4(vec3(0.035, 0.026, 0.016) * a, a);
}
`;

const PAPER_FRAG_SRC = `
precision highp float;
varying vec2 v_uv;
varying float v_facing;
varying float v_distToLip;
uniform sampler2D u_paper;
uniform sampler2D u_stock;
uniform vec4 u_params;
void main() {
  vec4 texel = texture2D(u_paper, v_uv);
  if (texel.a < 0.025) discard;
  float f = v_facing;
  vec3 front = texel.rgb / max(texel.a, 0.025);
  vec3 stock = texture2D(u_stock, v_uv).rgb;
  vec3 back = mix(stock, vec3(0.98, 0.962, 0.915), 0.22);
  float crown = sin(3.14159 * v_uv.x);
  float lip = smoothstep(0.87, 1.0, v_uv.y);
  float fold = smoothstep(0.15, 0.35, u_params.x);
  float selfShadow = exp(-abs(v_distToLip) / 29.0) * fold;
  back *= 0.79 + 0.115 * (-f) + 0.053 * crown + 0.045 * lip;
  back += 0.085 * exp(-14.0 * (f + 0.69) * (f + 0.69));
  front *= (0.76 + 0.24 * max(f, 0.0)) * (1.0 - 0.155 * selfShadow);
  back += 0.08 * smoothstep(0.997, 1.0, v_uv.y);
  vec3 color = mix(back, front, smoothstep(-0.14, 0.22, f));
  float rim = 1.0 - smoothstep(0.0, 0.15, abs(f - 0.075));
  color += vec3(1.0, 0.975, 0.91) * (0.095 * rim + 0.06 * smoothstep(0.996, 1.0, v_uv.y) * (1.0 - abs(f)));
  float alpha = texel.a * (1.0 - smoothstep(0.91, 1.0, u_params.x));
  gl_FragColor = vec4(color * alpha, alpha);
}
`;

export class WebGLPaperFlip {
  constructor(canvas) {
    this.canvas = canvas;
    const gl = canvas.getContext('webgl', {
      alpha: true,
      antialias: true,
      depth: true,
      premultipliedAlpha: true,
      preserveDrawingBuffer: false,
    });
    if (!gl) {
      this.supported = false;
      return;
    }
    this.gl = gl;
    this.supported = true;

    this.shadowProg = this._createProgram(VERT_SRC, SHADOW_FRAG_SRC);
    this.paperProg = this._createProgram(VERT_SRC, PAPER_FRAG_SRC);

    this.meshData = new Float32Array(PageGeometry.vertexCount * 7);
    this.shadowData = new Float32Array(PageGeometry.shadowCount * 7);

    this.meshVBO = gl.createBuffer();
    this.shadowVBO = gl.createBuffer();
    this.indexIBO = gl.createBuffer();
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, this.indexIBO);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, PageGeometry.indices, gl.STATIC_DRAW);

    this.paperTex = this._createTexture();
    this.stockTexMap = new Map();
    this.activeStockTex = null;
  }

  _compile(type, src) {
    const gl = this.gl;
    const sh = gl.createShader(type);
    gl.shaderSource(sh, src);
    gl.compileShader(sh);
    if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
      console.error('Shader compile error:', gl.getShaderInfoLog(sh));
    }
    return sh;
  }

  _createProgram(vs, fs) {
    const gl = this.gl;
    const p = gl.createProgram();
    gl.attachShader(p, this._compile(gl.VERTEX_SHADER, vs));
    gl.attachShader(p, this._compile(gl.FRAGMENT_SHADER, fs));
    gl.linkProgram(p);
    return {
      program: p,
      a_pos: gl.getAttribLocation(p, 'a_pos'),
      a_uv: gl.getAttribLocation(p, 'a_uv'),
      a_facing: gl.getAttribLocation(p, 'a_facing'),
      a_distToLip: gl.getAttribLocation(p, 'a_distToLip'),
      u_params: gl.getUniformLocation(p, 'u_params'),
      u_paper: gl.getUniformLocation(p, 'u_paper'),
      u_stock: gl.getUniformLocation(p, 'u_stock'),
    };
  }

  _createTexture() {
    const gl = this.gl;
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    return tex;
  }

  uploadPage(canvasSource, stockKey, stockImage) {
    if (!this.supported) return;
    const gl = this.gl;
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    gl.bindTexture(gl.TEXTURE_2D, this.paperTex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, canvasSource);

    if (!this.stockTexMap.has(stockKey) && stockImage) {
      const sTex = this._createTexture();
      gl.bindTexture(gl.TEXTURE_2D, sTex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, stockImage);
      this.stockTexMap.set(stockKey, sTex);
    }
    this.activeStockTex = this.stockTexMap.get(stockKey) || this.paperTex;
  }

  _bindAttribs(progInfo, buffer) {
    const gl = this.gl;
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    const stride = 7 * 4;
    gl.enableVertexAttribArray(progInfo.a_pos);
    gl.vertexAttribPointer(progInfo.a_pos, 3, gl.FLOAT, false, stride, 0);
    gl.enableVertexAttribArray(progInfo.a_uv);
    gl.vertexAttribPointer(progInfo.a_uv, 2, gl.FLOAT, false, stride, 3 * 4);
    gl.enableVertexAttribArray(progInfo.a_facing);
    gl.vertexAttribPointer(progInfo.a_facing, 1, gl.FLOAT, false, stride, 5 * 4);
    if (progInfo.a_distToLip >= 0) {
      gl.enableVertexAttribArray(progInfo.a_distToLip);
      gl.vertexAttribPointer(progInfo.a_distToLip, 1, gl.FLOAT, false, stride, 6 * 4);
    }
  }

  draw(progress, bias = 0.78) {
    if (!this.supported || !this.activeStockTex) return;
    const gl = this.gl;
    gl.viewport(0, 0, this.canvas.width, this.canvas.height);
    gl.clearColor(0, 0, 0, 0);
    gl.clearDepth(1);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

    PageGeometry.writeMesh(progress, bias, this.meshData, this.shadowData);

    // 1. Cast shadow pass onto lower sheet
    gl.useProgram(this.shadowProg.program);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.shadowVBO);
    gl.bufferData(gl.ARRAY_BUFFER, this.shadowData, gl.DYNAMIC_DRAW);
    this._bindAttribs(this.shadowProg, this.shadowVBO);
    gl.uniform4f(
      this.shadowProg.u_params,
      progress,
      DESIGN.paperWidth,
      DESIGN.sheetHeight,
      DESIGN.paperCorner
    );
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, PageGeometry.shadowCount);

    // 2. Curled paper pass
    gl.useProgram(this.paperProg.program);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.meshVBO);
    gl.bufferData(gl.ARRAY_BUFFER, this.meshData, gl.DYNAMIC_DRAW);
    this._bindAttribs(this.paperProg, this.meshVBO);
    gl.uniform4f(
      this.paperProg.u_params,
      progress,
      DESIGN.paperWidth,
      DESIGN.sheetHeight,
      DESIGN.paperCorner
    );

    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.paperTex);
    gl.uniform1i(this.paperProg.u_paper, 0);

    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, this.activeStockTex);
    gl.uniform1i(this.paperProg.u_stock, 1);

    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, this.indexIBO);
    gl.drawElements(gl.TRIANGLES, PageGeometry.indices.length, gl.UNSIGNED_SHORT, 0);
  }

  clear() {
    if (!this.supported) return;
    const gl = this.gl;
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  }
}

export function drawRoundedRectPath(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

export function drawPunchedHoles(ctx, dark, punchClear = true) {
  const holeR = 3.25;
  for (const center of DESIGN.ringCenters) {
    for (const offset of DESIGN.wireOffsets) {
      const cx = center + offset;
      const cy = DESIGN.holeY;
      ctx.save();
      ctx.beginPath();
      ctx.arc(cx, cy, holeR + 0.65, 0, Math.PI * 2);
      ctx.fillStyle = dark ? 'rgba(0,0,0,0.42)' : 'rgba(28,34,29,0.24)';
      ctx.fill();

      ctx.beginPath();
      ctx.arc(cx, cy + 0.35, holeR, 0, Math.PI * 2);
      ctx.strokeStyle = dark ? 'rgba(255,255,255,0.10)' : 'rgba(255,255,255,0.55)';
      ctx.lineWidth = 0.7;
      ctx.stroke();

      if (punchClear) {
        ctx.globalCompositeOperation = 'destination-out';
        ctx.beginPath();
        ctx.arc(cx, cy, holeR - 0.1, 0, Math.PI * 2);
        ctx.fillStyle = '#000';
        ctx.fill();
      }
      ctx.restore();
    }
  }
}

export function drawWireHalf(ctx, ringImg, isRear) {
  if (!ringImg || !ringImg.complete || !ringImg.naturalWidth) return;
  const sw = ringImg.naturalWidth;
  const sh = ringImg.naturalHeight / 2;
  const sy = isRear ? sh : 0;
  ctx.drawImage(
    ringImg,
    0,
    sy,
    sw,
    sh,
    DESIGN.paperOriginX,
    DESIGN.paperOriginY - DESIGN.bindingTop,
    DESIGN.paperWidth,
    DESIGN.bindingHeight
  );
}
