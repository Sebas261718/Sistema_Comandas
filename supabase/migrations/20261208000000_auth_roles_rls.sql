BEGIN;

-- Vincula el perfil operativo con la identidad administrada por Supabase Auth.
ALTER TABLE public.usuarios
  ADD COLUMN IF NOT EXISTS auth_user_id UUID UNIQUE
  REFERENCES auth.users(id) ON DELETE CASCADE;

-- Backfill para identidades que ya existan antes de aplicar esta migración.
INSERT INTO public.usuarios (auth_user_id, nombre, email)
SELECT
  au.id,
  COALESCE(NULLIF(au.raw_user_meta_data ->> 'nombre', ''), NULLIF(split_part(COALESCE(au.email, ''), '@', 1), ''), 'Usuario'),
  au.email
FROM auth.users AS au
WHERE au.email IS NOT NULL
ON CONFLICT (auth_user_id) DO UPDATE
SET email = EXCLUDED.email;

CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.usuarios (auth_user_id, nombre, email)
  VALUES (
    NEW.id,
    COALESCE(NULLIF(NEW.raw_user_meta_data ->> 'nombre', ''), NULLIF(split_part(COALESCE(NEW.email, ''), '@', 1), ''), 'Usuario'),
    NEW.email
  )
  ON CONFLICT (auth_user_id) DO UPDATE
  SET email = EXCLUDED.email;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created_comandas ON auth.users;
CREATE TRIGGER on_auth_user_created_comandas
AFTER INSERT OR UPDATE OF email ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- En esta fase cada cuenta de prueba tiene exactamente un rol operativo.
CREATE UNIQUE INDEX IF NOT EXISTS uq_usuario_un_rol
  ON public.usuario_roles (usuario_id);

CREATE OR REPLACE FUNCTION public.current_usuario_id()
RETURNS BIGINT
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT u.id
  FROM public.usuarios AS u
  WHERE u.auth_user_id = (SELECT auth.uid())
    AND u.activo = TRUE
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.has_app_role(required_role TEXT)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.usuario_roles AS ur
    JOIN public.usuarios AS u ON u.id = ur.usuario_id
    WHERE u.auth_user_id = (SELECT auth.uid())
      AND u.activo = TRUE
      AND ur.rol = required_role
  );
$$;

CREATE OR REPLACE FUNCTION public.get_my_role()
RETURNS TEXT
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT ur.rol
  FROM public.usuario_roles AS ur
  JOIN public.usuarios AS u ON u.id = ur.usuario_id
  WHERE u.auth_user_id = (SELECT auth.uid())
    AND u.activo = TRUE
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.current_usuario_id() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.has_app_role(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_my_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_usuario_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_app_role(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_role() TO authenticated;

-- Activación de RLS en todas las tablas del esquema operativo.
ALTER TABLE public.usuarios ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.usuario_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categorias ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platillos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.jornadas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.comandas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.items_comanda ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.modificadores_item ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pagos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.comanda_eventos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.resumen_jornada_categoria ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.resumen_jornada_producto ENABLE ROW LEVEL SECURITY;

-- El perfil y el rol solo son visibles para su propietario y administración.
DROP POLICY IF EXISTS usuarios_select_self_or_admin ON public.usuarios;
CREATE POLICY usuarios_select_self_or_admin ON public.usuarios
FOR SELECT TO authenticated
USING (auth_user_id = (SELECT auth.uid()) OR public.has_app_role('administrador'));

DROP POLICY IF EXISTS usuarios_admin_all ON public.usuarios;
CREATE POLICY usuarios_admin_all ON public.usuarios
FOR ALL TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

DROP POLICY IF EXISTS usuario_roles_select_self_or_admin ON public.usuario_roles;
CREATE POLICY usuario_roles_select_self_or_admin ON public.usuario_roles
FOR SELECT TO authenticated
USING (
  usuario_id = (SELECT public.current_usuario_id())
  OR public.has_app_role('administrador')
);

DROP POLICY IF EXISTS usuario_roles_admin_all ON public.usuario_roles;
CREATE POLICY usuario_roles_admin_all ON public.usuario_roles
FOR ALL TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

-- Catálogo: mesero consulta; administrador administra.
DROP POLICY IF EXISTS categorias_read_staff ON public.categorias;
CREATE POLICY categorias_read_staff ON public.categorias
FOR SELECT TO authenticated
USING (
  public.has_app_role('administrador')
  OR public.has_app_role('mesero')
);

DROP POLICY IF EXISTS categorias_admin_all ON public.categorias;
CREATE POLICY categorias_admin_all ON public.categorias
FOR ALL TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

DROP POLICY IF EXISTS platillos_read_staff ON public.platillos;
CREATE POLICY platillos_read_staff ON public.platillos
FOR SELECT TO authenticated
USING (
  public.has_app_role('administrador')
  OR public.has_app_role('mesero')
);

DROP POLICY IF EXISTS platillos_admin_all ON public.platillos;
CREATE POLICY platillos_admin_all ON public.platillos
FOR ALL TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

DROP POLICY IF EXISTS jornadas_read_staff ON public.jornadas;
CREATE POLICY jornadas_read_staff ON public.jornadas
FOR SELECT TO authenticated
USING (
  public.has_app_role('administrador')
  OR public.has_app_role('mesero')
  OR public.has_app_role('taquero')
);

DROP POLICY IF EXISTS jornadas_admin_all ON public.jornadas;
CREATE POLICY jornadas_admin_all ON public.jornadas
FOR ALL TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

-- Mesero crea y consulta sus propias comandas; taquero consulta la cola activa.
DROP POLICY IF EXISTS comandas_select_by_role ON public.comandas;
CREATE POLICY comandas_select_by_role ON public.comandas
FOR SELECT TO authenticated
USING (
  public.has_app_role('administrador')
  OR (
    public.has_app_role('mesero')
    AND created_by = (SELECT public.current_usuario_id())
  )
  OR (
    public.has_app_role('taquero')
    AND estado_operativo IN ('en_cola', 'en_preparacion', 'lista')
  )
);

DROP POLICY IF EXISTS comandas_insert_waiter ON public.comandas;
CREATE POLICY comandas_insert_waiter ON public.comandas
FOR INSERT TO authenticated
WITH CHECK (
  created_by = (SELECT public.current_usuario_id())
  AND (
    public.has_app_role('mesero')
    OR public.has_app_role('administrador')
  )
);

DROP POLICY IF EXISTS comandas_update_admin ON public.comandas;
CREATE POLICY comandas_update_admin ON public.comandas
FOR UPDATE TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

DROP POLICY IF EXISTS comandas_update_taquero ON public.comandas;
CREATE POLICY comandas_update_taquero ON public.comandas
FOR UPDATE TO authenticated
USING (
  public.has_app_role('taquero')
  AND estado_operativo IN ('en_cola', 'en_preparacion', 'lista')
)
WITH CHECK (
  public.has_app_role('taquero')
  AND estado_operativo IN ('en_cola', 'en_preparacion', 'lista', 'entregada')
);

DROP POLICY IF EXISTS comandas_delete_admin ON public.comandas;
CREATE POLICY comandas_delete_admin ON public.comandas
FOR DELETE TO authenticated
USING (public.has_app_role('administrador'));

-- Los ítems y modificadores heredan el alcance de la comanda padre.
DROP POLICY IF EXISTS items_select_by_role ON public.items_comanda;
CREATE POLICY items_select_by_role ON public.items_comanda
FOR SELECT TO authenticated
USING (
  public.has_app_role('administrador')
  OR EXISTS (
    SELECT 1 FROM public.comandas AS c
    WHERE c.id = items_comanda.comanda_id
      AND (
        (public.has_app_role('mesero') AND c.created_by = (SELECT public.current_usuario_id()))
        OR public.has_app_role('taquero')
      )
  )
);

DROP POLICY IF EXISTS items_insert_waiter ON public.items_comanda;
CREATE POLICY items_insert_waiter ON public.items_comanda
FOR INSERT TO authenticated
WITH CHECK (
  public.has_app_role('administrador')
  OR (
    public.has_app_role('mesero')
    AND EXISTS (
      SELECT 1 FROM public.comandas AS c
      WHERE c.id = items_comanda.comanda_id
        AND c.created_by = (SELECT public.current_usuario_id())
    )
  )
);

DROP POLICY IF EXISTS items_admin_mutation ON public.items_comanda;
CREATE POLICY items_admin_mutation ON public.items_comanda
FOR UPDATE TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

DROP POLICY IF EXISTS items_admin_delete ON public.items_comanda;
CREATE POLICY items_admin_delete ON public.items_comanda
FOR DELETE TO authenticated
USING (public.has_app_role('administrador'));

DROP POLICY IF EXISTS modificadores_select_by_role ON public.modificadores_item;
CREATE POLICY modificadores_select_by_role ON public.modificadores_item
FOR SELECT TO authenticated
USING (
  public.has_app_role('administrador')
  OR EXISTS (
    SELECT 1
    FROM public.items_comanda AS i
    JOIN public.comandas AS c ON c.id = i.comanda_id
    WHERE i.id = modificadores_item.item_id
      AND (
        (public.has_app_role('mesero') AND c.created_by = (SELECT public.current_usuario_id()))
        OR public.has_app_role('taquero')
      )
  )
);

DROP POLICY IF EXISTS modificadores_insert_waiter ON public.modificadores_item;
CREATE POLICY modificadores_insert_waiter ON public.modificadores_item
FOR INSERT TO authenticated
WITH CHECK (
  public.has_app_role('administrador')
  OR (
    public.has_app_role('mesero')
    AND EXISTS (
      SELECT 1
      FROM public.items_comanda AS i
      JOIN public.comandas AS c ON c.id = i.comanda_id
      WHERE i.id = modificadores_item.item_id
        AND c.created_by = (SELECT public.current_usuario_id())
    )
  )
);

DROP POLICY IF EXISTS modificadores_admin_mutation ON public.modificadores_item;
CREATE POLICY modificadores_admin_mutation ON public.modificadores_item
FOR UPDATE TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

DROP POLICY IF EXISTS modificadores_admin_delete ON public.modificadores_item;
CREATE POLICY modificadores_admin_delete ON public.modificadores_item
FOR DELETE TO authenticated
USING (public.has_app_role('administrador'));

-- Pagos: mesero registra pagos de sus comandas; administración audita.
DROP POLICY IF EXISTS pagos_select_by_role ON public.pagos;
CREATE POLICY pagos_select_by_role ON public.pagos
FOR SELECT TO authenticated
USING (
  public.has_app_role('administrador')
  OR (
    public.has_app_role('mesero')
    AND EXISTS (
      SELECT 1 FROM public.comandas AS c
      WHERE c.id = pagos.comanda_id
        AND c.created_by = (SELECT public.current_usuario_id())
    )
  )
);

DROP POLICY IF EXISTS pagos_insert_by_role ON public.pagos;
CREATE POLICY pagos_insert_by_role ON public.pagos
FOR INSERT TO authenticated
WITH CHECK (
  registrado_por = (SELECT public.current_usuario_id())
  AND (
    public.has_app_role('administrador')
    OR (
      public.has_app_role('mesero')
      AND EXISTS (
        SELECT 1 FROM public.comandas AS c
        WHERE c.id = pagos.comanda_id
          AND c.created_by = (SELECT public.current_usuario_id())
      )
    )
  )
);

DROP POLICY IF EXISTS pagos_admin_update ON public.pagos;
CREATE POLICY pagos_admin_update ON public.pagos
FOR UPDATE TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

DROP POLICY IF EXISTS pagos_admin_delete ON public.pagos;
CREATE POLICY pagos_admin_delete ON public.pagos
FOR DELETE TO authenticated
USING (public.has_app_role('administrador'));

-- Bitácora: todos los actores operativos consultan eventos de producción.
DROP POLICY IF EXISTS eventos_select_by_role ON public.comanda_eventos;
CREATE POLICY eventos_select_by_role ON public.comanda_eventos
FOR SELECT TO authenticated
USING (
  public.has_app_role('administrador')
  OR public.has_app_role('taquero')
  OR (
    public.has_app_role('mesero')
    AND EXISTS (
      SELECT 1 FROM public.comandas AS c
      WHERE c.id = comanda_eventos.comanda_id
        AND c.created_by = (SELECT public.current_usuario_id())
    )
  )
);

DROP POLICY IF EXISTS eventos_insert_by_role ON public.comanda_eventos;
CREATE POLICY eventos_insert_by_role ON public.comanda_eventos
FOR INSERT TO authenticated
WITH CHECK (
  actor_id = (SELECT public.current_usuario_id())
  AND (
    public.has_app_role('administrador')
    OR public.has_app_role('taquero')
    OR (
      public.has_app_role('mesero')
      AND EXISTS (
        SELECT 1 FROM public.comandas AS c
        WHERE c.id = comanda_eventos.comanda_id
          AND c.created_by = (SELECT public.current_usuario_id())
      )
    )
  )
);

DROP POLICY IF EXISTS eventos_admin_update ON public.comanda_eventos;
CREATE POLICY eventos_admin_update ON public.comanda_eventos
FOR UPDATE TO authenticated
USING (public.has_app_role('administrador'))
WITH CHECK (public.has_app_role('administrador'));

DROP POLICY IF EXISTS eventos_admin_delete ON public.comanda_eventos;
CREATE POLICY eventos_admin_delete ON public.comanda_eventos
FOR DELETE TO authenticated
USING (public.has_app_role('administrador'));

-- Los resúmenes financieros solo se exponen al administrador.
DROP POLICY IF EXISTS resumen_categoria_admin_read ON public.resumen_jornada_categoria;
CREATE POLICY resumen_categoria_admin_read ON public.resumen_jornada_categoria
FOR SELECT TO authenticated
USING (public.has_app_role('administrador'));

DROP POLICY IF EXISTS resumen_producto_admin_read ON public.resumen_jornada_producto;
CREATE POLICY resumen_producto_admin_read ON public.resumen_jornada_producto
FOR SELECT TO authenticated
USING (public.has_app_role('administrador'));

-- Privilegios SQL explícitos: RLS determina qué filas puede usar cada rol.
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT ON public.usuarios, public.usuario_roles, public.categorias,
  public.platillos, public.jornadas, public.comandas, public.items_comanda,
  public.modificadores_item, public.pagos, public.comanda_eventos,
  public.resumen_jornada_categoria, public.resumen_jornada_producto TO authenticated;

GRANT INSERT ON public.comandas, public.items_comanda, public.modificadores_item,
  public.pagos, public.comanda_eventos TO authenticated;

GRANT UPDATE (estado_operativo, preparation_started_at, ready_at, delivered_at)
  ON public.comandas TO authenticated;

GRANT INSERT, UPDATE, DELETE ON public.usuarios, public.usuario_roles,
  public.categorias, public.platillos, public.jornadas, public.items_comanda,
  public.modificadores_item, public.pagos, public.comanda_eventos,
  public.resumen_jornada_categoria, public.resumen_jornada_producto TO authenticated;

GRANT DELETE ON public.comandas TO authenticated;

GRANT USAGE, SELECT ON SEQUENCE public.categorias_id_seq,
  public.platillos_id_seq, public.jornadas_id_seq, public.items_comanda_id_seq,
  public.modificadores_item_id_seq, public.pagos_id_seq,
  public.comanda_eventos_id_seq TO authenticated;

COMMIT;
