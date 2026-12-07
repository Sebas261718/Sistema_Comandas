BEGIN;

CREATE TABLE usuarios (
  id BIGSERIAL PRIMARY KEY,
  nombre VARCHAR(100) NOT NULL,
  email VARCHAR(255) UNIQUE,
  activo BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE usuario_roles (
  usuario_id BIGINT NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
  rol VARCHAR(30) NOT NULL CHECK (rol IN ('mesero', 'taquero', 'administrador')),
  asignado_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (usuario_id, rol)
);

CREATE TABLE categorias (
  id BIGSERIAL PRIMARY KEY,
  nombre VARCHAR(60) NOT NULL UNIQUE,
  activa BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE platillos (
  id BIGSERIAL PRIMARY KEY,
  categoria_id BIGINT NOT NULL REFERENCES categorias(id),
  nombre VARCHAR(100) NOT NULL,
  precio NUMERIC(10,2) NOT NULL CHECK (precio >= 0),
  activo BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE jornadas (
  id BIGSERIAL PRIMARY KEY,
  folio_jornada BIGINT GENERATED ALWAYS AS IDENTITY UNIQUE,
  iniciada_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  cerrada_at TIMESTAMPTZ,
  cerrada_por BIGINT REFERENCES usuarios(id),
  estado VARCHAR(12) NOT NULL DEFAULT 'abierta'
    CHECK (estado IN ('abierta','cerrada')),
  resumen_generado_at TIMESTAMPTZ,
  CHECK (
    (estado = 'abierta' AND cerrada_at IS NULL) OR
    (estado = 'cerrada' AND cerrada_at IS NOT NULL)
  )
);

CREATE UNIQUE INDEX uq_jornada_abierta
  ON jornadas ((estado))
  WHERE estado = 'abierta';

CREATE TABLE comandas (
  id UUID PRIMARY KEY,
  jornada_id BIGINT NOT NULL REFERENCES jornadas(id),
  folio_diario INTEGER NOT NULL CHECK (folio_diario > 0),
  nombre_cliente VARCHAR(100),
  tipo_orden VARCHAR(20) NOT NULL DEFAULT 'general'
    CHECK (tipo_orden IN ('general','llevar')),
  estado_operativo VARCHAR(20) NOT NULL DEFAULT 'en_cola'
    CHECK (estado_operativo IN (
      'en_cola','en_preparacion','lista','entregada','cancelada'
    )),
  estado_pago VARCHAR(20) NOT NULL DEFAULT 'pendiente'
    CHECK (estado_pago IN ('pendiente','parcial','pagada','ajuste_requerido')),
  total NUMERIC(12,2) NOT NULL CHECK (total >= 0),
  captured_at TIMESTAMPTZ,
  received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  preparation_started_at TIMESTAMPTZ,
  ready_at TIMESTAMPTZ,
  delivered_at TIMESTAMPTZ,
  cancelled_at TIMESTAMPTZ,
  cancellation_reason TEXT,
  created_by BIGINT NOT NULL REFERENCES usuarios(id),
  idempotency_key UUID NOT NULL UNIQUE,
  UNIQUE (jornada_id, folio_diario),
  CHECK (
    estado_operativo <> 'cancelada' OR (
      cancellation_reason IS NOT NULL AND
      length(btrim(cancellation_reason)) > 0 AND
      cancelled_at IS NOT NULL
    )
  )
);

CREATE TABLE items_comanda (
  id BIGSERIAL PRIMARY KEY,
  comanda_id UUID NOT NULL REFERENCES comandas(id) ON DELETE CASCADE,
  platillo_id BIGINT REFERENCES platillos(id),
  nombre_producto_historico VARCHAR(100) NOT NULL,
  categoria_historica VARCHAR(60) NOT NULL,
  cantidad INTEGER NOT NULL CHECK (cantidad > 0),
  precio_unitario NUMERIC(10,2) NOT NULL CHECK (precio_unitario >= 0),
  subtotal NUMERIC(12,2) NOT NULL CHECK (subtotal >= 0),
  notas TEXT
);

CREATE TABLE modificadores_item (
  id BIGSERIAL PRIMARY KEY,
  item_id BIGINT NOT NULL REFERENCES items_comanda(id) ON DELETE CASCADE,
  nombre VARCHAR(80) NOT NULL
);

CREATE TABLE pagos (
  id BIGSERIAL PRIMARY KEY,
  comanda_id UUID NOT NULL REFERENCES comandas(id),
  metodo VARCHAR(20) NOT NULL
    CHECK (metodo IN ('efectivo','transferencia','tarjeta')),
  importe NUMERIC(12,2) NOT NULL CHECK (importe > 0),
  efectivo_recibido NUMERIC(12,2) CHECK (efectivo_recibido IS NULL OR efectivo_recibido >= 0),
  cambio_entregado NUMERIC(12,2) NOT NULL DEFAULT 0
    CHECK (cambio_entregado >= 0),
  verificacion_manual BOOLEAN NOT NULL DEFAULT FALSE,
  referencia TEXT,
  registrado_por BIGINT NOT NULL REFERENCES usuarios(id),
  registrado_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (
    metodo <> 'efectivo' OR
    efectivo_recibido IS NULL OR
    efectivo_recibido >= importe
  )
);

CREATE TABLE comanda_eventos (
  id BIGSERIAL PRIMARY KEY,
  comanda_id UUID NOT NULL REFERENCES comandas(id),
  actor_id BIGINT REFERENCES usuarios(id),
  tipo_evento VARCHAR(40) NOT NULL,
  estado_anterior VARCHAR(30),
  estado_nuevo VARCHAR(30),
  motivo TEXT,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE resumen_jornada_categoria (
  jornada_id BIGINT NOT NULL REFERENCES jornadas(id),
  categoria_nombre VARCHAR(60) NOT NULL,
  unidades INTEGER NOT NULL DEFAULT 0 CHECK (unidades >= 0),
  total_ventas NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (total_ventas >= 0),
  PRIMARY KEY (jornada_id, categoria_nombre)
);

CREATE TABLE resumen_jornada_producto (
  jornada_id BIGINT NOT NULL REFERENCES jornadas(id),
  platillo_id BIGINT,
  nombre_producto_historico VARCHAR(100) NOT NULL,
  categoria_historica VARCHAR(60) NOT NULL,
  unidades INTEGER NOT NULL DEFAULT 0 CHECK (unidades >= 0),
  total_ventas NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (total_ventas >= 0),
  PRIMARY KEY (jornada_id, nombre_producto_historico, categoria_historica)
);

CREATE INDEX idx_comandas_jornada_estado
  ON comandas (jornada_id, estado_operativo, received_at, id);
CREATE INDEX idx_comandas_received
  ON comandas (received_at);
CREATE INDEX idx_items_comanda
  ON items_comanda (comanda_id);
CREATE INDEX idx_pagos_comanda
  ON pagos (comanda_id, registrado_at);
CREATE INDEX idx_eventos_comanda
  ON comanda_eventos (comanda_id, created_at);

COMMIT;