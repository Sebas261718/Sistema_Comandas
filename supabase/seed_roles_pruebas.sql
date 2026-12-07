-- Ejecutar manualmente después de crear las tres cuentas en Supabase Auth.
-- Correos reservados para pruebas; no reutilizar en producción.

DO $$
BEGIN
  IF (
    SELECT COUNT(*)
    FROM public.usuarios
    WHERE email IN (
      'admin.pruebas@lospepes.test',
      'mesero.pruebas@lospepes.test',
      'taquero.pruebas@lospepes.test'
    )
  ) <> 3 THEN
    RAISE EXCEPTION
      'Faltan perfiles Auth. Crea primero las tres cuentas de prueba en Authentication > Users.';
  END IF;
END;
$$;

INSERT INTO public.usuario_roles (usuario_id, rol)
SELECT id, 'administrador'
FROM public.usuarios
WHERE email = 'admin.pruebas@lospepes.test'
ON CONFLICT (usuario_id) DO UPDATE SET rol = EXCLUDED.rol;

INSERT INTO public.usuario_roles (usuario_id, rol)
SELECT id, 'mesero'
FROM public.usuarios
WHERE email = 'mesero.pruebas@lospepes.test'
ON CONFLICT (usuario_id) DO UPDATE SET rol = EXCLUDED.rol;

INSERT INTO public.usuario_roles (usuario_id, rol)
SELECT id, 'taquero'
FROM public.usuarios
WHERE email = 'taquero.pruebas@lospepes.test'
ON CONFLICT (usuario_id) DO UPDATE SET rol = EXCLUDED.rol;
