"""Panel del administrador (sysadmin): crear usuarios (LOGIN + USER + GRANT, igual que el ejemplo
de la maestra), habilitarlos o deshabilitarlos, cambiar contraseñas, respaldar y restaurar la base."""
import re
from datetime import datetime
from tkinter import messagebox

import customtkinter as ctk
import pyodbc

from db import BASE, err_msg
from permisos import PERMISOS
from ui import (CARD, CHIP, F, MUTED, RED, Chips, FormDialog, TopBar, boton, entrada,
                fmt_fecha, limpiar, stat, tabla, titulo)

SECCIONES = ["Usuarios", "Respaldos", "Bitácora"]
ROLES = ["mesero", "cliente", "gerente", "admin"]
LOGIN_OK = re.compile(r"[a-z][a-z0-9_]{2,29}")
ARCHIVO_OK = re.compile(r"[\w\-. :\\/]+\.bak", re.IGNORECASE)


def comillas(texto):
    """Para meter un texto dentro de '...' en SQL: una comilla se escribe dos veces."""
    return texto.replace("'", "''")


class PanelAdmin(ctk.CTkFrame):
    def __init__(self, app):
        super().__init__(app, fg_color="transparent")
        self.app, self.db, self.yo = app, app.db, app.yo
        TopBar(self, app, f"Administrador · {self.db.usuario}").pack(fill="x")
        nav = ctk.CTkFrame(self, fg_color="transparent")
        nav.pack(fill="x", padx=20, pady=(14, 0))
        self.chips = Chips(nav, SECCIONES, self.ir)
        self.chips.pack(side="left")
        self.work = ctk.CTkFrame(self, fg_color="transparent")
        self.work.pack(fill="both", expand=True, padx=20, pady=14)
        self.ir("Usuarios")

    def ir(self, seccion):
        self.seccion = seccion
        self.chips.select(seccion, notify=False)
        limpiar(self.work)
        s = ctk.CTkScrollableFrame(self.work, fg_color="transparent")
        s.pack(fill="both", expand=True)
        {"Usuarios": self.usuarios, "Respaldos": self.respaldos, "Bitácora": self.bitacora}[seccion](s)

    def bitacora_add(self, accion, detalle):
        self.db.run("INSERT INTO seguridad.bitacora_admin (accion, detalle, ejecutado_por) VALUES (?, ?, ?)",
                    accion, detalle[:500], self.db.usuario)

    # ------------------------- USUARIOS -------------------------
    def usuarios(self, s):
        head = ctk.CTkFrame(s, fg_color="transparent")
        head.pack(fill="x")
        titulo(head, "Usuarios").pack(side="left")
        boton(head, "+ Nuevo usuario", lambda: NuevoUsuario(self)).pack(side="right")
        ctk.CTkLabel(s, text="Cada usuario es un LOGIN de SQL Server con su USER en la base y los permisos "
                             "de su rol.", text_color=MUTED).pack(anchor="w", pady=(0, 10))
        us = self.db.query(
            "SELECT U.login_sql, U.rol, U.activo, U.creado, "
            "ISNULL((SELECT G.nombre + ' ' + G.apellido FROM personal.gerente AS G WHERE G.id_gerente = U.id_gerente), "
            "ISNULL((SELECT M.nombre + ' ' + M.apellido FROM personal.mesero AS M WHERE M.id_mesero = U.id_mesero), "
            "ISNULL((SELECT C.nombre + ' ' + C.apellido FROM reservaciones.cliente AS C "
            "WHERE C.id_cliente = U.id_cliente), ''))) AS persona "
            "FROM seguridad.usuario AS U ORDER BY U.rol, U.login_sql")
        filas = [[u.login_sql, u.rol.capitalize(), u.persona, fmt_fecha(u.creado, False),
                  "Habilitado" if u.activo else "Deshabilitado"] for u in us]

        def acciones(i):
            u = us[i]
            if u.login_sql == self.db.usuario:
                return [("Contraseña", lambda u=u: self.cambiar_clave(u), False)]
            return [("Deshabilitar" if u.activo else "Habilitar", lambda u=u: self.habilitar(u), not u.activo),
                    ("Contraseña", lambda u=u: self.cambiar_clave(u), False)]
        tabla(s, [("Usuario", 120, "w"), ("Rol", 80, "w"), ("Persona", 200, "w"), ("Alta", 90, "w"),
                  ("Estado", 110, "w")], filas, acciones,
              resaltar=lambda i: None if us[i].activo else "rojo").pack(fill="x")

    def habilitar(self, u):
        accion = "DISABLE" if u.activo else "ENABLE"
        texto = "deshabilitar" if u.activo else "habilitar"
        if not messagebox.askyesno("Usuario", f"¿Seguro que quieres {texto} a «{u.login_sql}»?"):
            return
        try:
            self.db.run(f"ALTER LOGIN [{u.login_sql}] {accion}")
            self.db.run("UPDATE seguridad.usuario SET activo = ? WHERE login_sql = ?",
                        0 if u.activo else 1, u.login_sql)
            self.bitacora_add("DESHABILITAR" if u.activo else "HABILITAR", u.login_sql)
        except pyodbc.Error as e:
            messagebox.showerror("Error", err_msg(e))
        self.ir("Usuarios")

    def cambiar_clave(self, u):
        def ok(d):
            if len(d["clave"]) < 8:
                return "La contraseña debe tener al menos 8 caracteres."
            if d["clave"] != d["clave2"]:
                return "Las contraseñas no coinciden."
            try:
                self.db.run(f"ALTER LOGIN [{u.login_sql}] WITH PASSWORD = '{comillas(d['clave'])}'")
                self.bitacora_add("CONTRASEÑA", u.login_sql)
            except pyodbc.Error as e:
                return err_msg(e)
            messagebox.showinfo("Listo", f"Se cambió la contraseña de «{u.login_sql}».")
            return None
        FormDialog(self, f"Contraseña de {u.login_sql}", [
            dict(k="clave", label="Nueva contraseña", tipo="clave"),
            dict(k="clave2", label="Repítela", tipo="clave")], ok)

    def crear_usuario(self, login, clave, rol, id_gerente, id_mesero, cliente):
        """Mismos pasos que el documento de la maestra: CREATE LOGIN -> CREATE USER -> GRANT.
        Regresa un texto de error o None."""
        hecho = []
        try:
            if cliente:     # cliente nuevo: primero su registro en la tabla de clientes
                r = self.db.query(
                    "SET NOCOUNT ON; "
                    "INSERT INTO reservaciones.cliente (nombre, apellido, telefono, email) VALUES (?, ?, ?, ?); "
                    "SELECT CAST(SCOPE_IDENTITY() AS INT) AS id_cliente;", *cliente)
                cliente_id = r[0][0]
                hecho.append(("cliente", cliente_id))
            else:
                cliente_id = None
            # 1. LOGIN a nivel servidor
            self.db.run(f"CREATE LOGIN [{login}] WITH PASSWORD = '{comillas(clave)}', "
                        f"DEFAULT_DATABASE = [{BASE}], CHECK_POLICY = ON, CHECK_EXPIRATION = OFF")
            hecho.append(("login", login))
            if rol == "admin":
                self.db.run(f"ALTER SERVER ROLE sysadmin ADD MEMBER [{login}]")
            else:
                # 2. USER dentro de la base   3. GRANT según el rol
                self.db.run(f"CREATE USER [{login}] FOR LOGIN [{login}]")
                hecho.append(("user", login))
                for g in PERMISOS[rol]:
                    self.db.run(g.format(u=f"[{login}]"))
            self.db.run("INSERT INTO seguridad.usuario (login_sql, rol, id_gerente, id_mesero, id_cliente) "
                        "VALUES (?, ?, ?, ?, ?)", login, rol, id_gerente, id_mesero, cliente_id)
            self.bitacora_add("CREAR_USUARIO", f"{login} ({rol})")
            return None
        except pyodbc.Error as e:
            # Si algo falló a la mitad, se deshace lo que sí se alcanzó a crear
            for tipo, valor in reversed(hecho):
                try:
                    if tipo == "user":
                        self.db.run(f"DROP USER [{valor}]")
                    elif tipo == "login":
                        self.db.run(f"DROP LOGIN [{valor}]")
                    elif tipo == "cliente":
                        self.db.run("DELETE FROM reservaciones.cliente WHERE id_cliente = ?", valor)
                except pyodbc.Error:
                    pass
            return err_msg(e)

    # ------------------------- RESPALDOS -------------------------
    def respaldos(self, s):
        titulo(s, "Respaldos").pack(anchor="w")
        ctk.CTkLabel(s, text=f"Respalda y restaura la base {BASE}. Los archivos .bak se guardan en la carpeta de "
                             "respaldos de SQL Server (Backup) si no escribes otra ruta.",
                     text_color=MUTED, wraplength=900, justify="left").pack(anchor="w", pady=(0, 12))
        k = ctk.CTkFrame(s, fg_color="transparent")
        k.pack(fill="x")
        ult = self.db.query("SELECT TOP 1 fecha, detalle FROM seguridad.bitacora_admin "
                            "WHERE accion = 'RESPALDO' ORDER BY fecha DESC")
        stat(k, "Último respaldo", fmt_fecha(ult[0].fecha) if ult else "Ninguno", destacado=True).pack(side="left", padx=(0, 8))
        acciones = ctk.CTkFrame(s, fg_color=CARD, corner_radius=14)
        acciones.pack(fill="x", pady=14)
        boton(acciones, "Respaldar ahora", self.respaldar, height=44).pack(side="left", padx=16, pady=14)
        self.archivo = entrada(acciones, "Archivo .bak para restaurar (ej. RestauranteTontotiuh_20261207.bak)", width=460)
        self.archivo.pack(side="left", padx=8)
        boton(acciones, "Restaurar", lambda: self.restaurar(self.archivo.get().strip()), oscuro=False,
              height=44).pack(side="left", padx=8)
        self.estado = ctk.CTkLabel(s, text="", text_color=MUTED)
        self.estado.pack(anchor="w")

        titulo(s, "Respaldos hechos desde la app", 18).pack(anchor="w", pady=(16, 6))
        hechos = self.db.query("SELECT fecha, detalle, ejecutado_por FROM seguridad.bitacora_admin "
                               "WHERE accion = 'RESPALDO' ORDER BY fecha DESC")
        tabla(s, [("Fecha", 140, "w"), ("Archivo", 360, "w"), ("Hizo", 100, "w")],
              [[fmt_fecha(h.fecha), h.detalle, h.ejecutado_por] for h in hechos],
              lambda i: [("Restaurar", lambda h=hechos[i]: self.restaurar(h.detalle), False)]).pack(fill="x")

    def avisar(self, texto):
        self.estado.configure(text=texto)
        self.update()

    def respaldar(self):
        archivo = f"{BASE}_{datetime.now():%Y%m%d_%H%M%S}.bak"
        self.avisar("Respaldando…")
        try:
            master = self.db.otra_base("master")
            master.run(f"BACKUP DATABASE [{BASE}] TO DISK = '{comillas(archivo)}' WITH INIT")
            master.cerrar()
            self.bitacora_add("RESPALDO", archivo)
        except pyodbc.Error as e:
            self.avisar("")
            return messagebox.showerror("No se pudo respaldar", err_msg(e))
        messagebox.showinfo("Respaldo listo", f"Se guardó {archivo}")
        self.ir("Respaldos")

    def restaurar(self, archivo):
        if not ARCHIVO_OK.fullmatch(archivo or ""):
            return messagebox.showwarning("Archivo", "Escribe el nombre del archivo .bak a restaurar.")
        if not messagebox.askyesno("Restaurar base",
                                   f"Se va a reemplazar TODA la base {BASE} con el respaldo:\n{archivo}\n\n"
                                   "Todo lo que se haya hecho después de ese respaldo se pierde y se "
                                   "desconecta a quien esté usando el sistema. ¿Continuar?"):
            return
        self.avisar("Restaurando… no cierres la ventana")
        self.db.cerrar()                     # no se puede restaurar estando conectado a la base
        error = None
        try:
            master = self.db.otra_base("master")
            try:
                master.run(f"ALTER DATABASE [{BASE}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE")
                master.run(f"RESTORE DATABASE [{BASE}] FROM DISK = '{comillas(archivo)}' WITH REPLACE")
            finally:
                master.run(f"ALTER DATABASE [{BASE}] SET MULTI_USER")
                master.cerrar()
        except pyodbc.Error as e:
            error = err_msg(e)
        self.db.conectar()
        if error:
            self.avisar("")
            return messagebox.showerror("No se pudo restaurar", error)
        self.bitacora_add("RESTAURACION", archivo)
        messagebox.showinfo("Restauración lista", f"La base quedó como en el respaldo {archivo}")
        self.ir("Respaldos")

    # ------------------------- BITÁCORA -------------------------
    def bitacora(self, s):
        titulo(s, "Bitácora del administrador").pack(anchor="w", pady=(0, 10))
        b = self.db.query("SELECT TOP 200 fecha, accion, detalle, ejecutado_por FROM seguridad.bitacora_admin "
                          "ORDER BY fecha DESC")
        tabla(s, [("Fecha", 140, "w"), ("Acción", 130, "w"), ("Detalle", 380, "w"), ("Hizo", 100, "w")],
              [[fmt_fecha(x.fecha), x.accion, x.detalle, x.ejecutado_por] for x in b]).pack(fill="x")


class NuevoUsuario(ctk.CTkToplevel):
    """Formulario que cambia según el rol: mesero/gerente se ligan a una persona que ya existe;
    un cliente nuevo se da de alta aquí mismo."""
    def __init__(self, panel):
        super().__init__(panel)
        self.panel, self.db = panel, panel.db
        self.title("Nuevo usuario")
        self.geometry("460x720")
        self.after(100, self.grab_set)
        titulo(self, "Nuevo usuario", 22).pack(anchor="w", padx=30, pady=(22, 2))
        ctk.CTkLabel(self, text="Se crea el LOGIN, su USER en la base y sus permisos.",
                     text_color=MUTED).pack(anchor="w", padx=30, pady=(0, 10))
        self.login = entrada(self, "Usuario (minúsculas, sin espacios)", width=400)
        self.login.pack(padx=30, pady=4)
        self.clave = entrada(self, "Contraseña (mín. 8, con mayúscula, número y símbolo)", width=400, show="•")
        self.clave.pack(padx=30, pady=4)
        ctk.CTkLabel(self, text="Rol", text_color=MUTED).pack(anchor="w", padx=30, pady=(8, 0))
        self.rol = "mesero"
        Chips(self, ROLES, self.set_rol, value="mesero").pack(anchor="w", padx=27, pady=4)
        self.extra = ctk.CTkFrame(self, fg_color="transparent")
        self.extra.pack(fill="x", padx=30, pady=6)
        self.err = ctk.CTkLabel(self, text="", text_color=RED, wraplength=400)
        self.err.pack(pady=4)
        boton(self, "Crear usuario", self.crear, height=46, corner_radius=8).pack(fill="x", padx=30, pady=(0, 18))
        self.set_rol("mesero")

    def set_rol(self, rol):
        self.rol = rol
        limpiar(self.extra)
        self.combo = None
        self.cli = {}
        if rol == "mesero":
            self.personas = self.db.query(
                "SELECT id_mesero AS id, nombre + ' ' + apellido AS nombre FROM personal.mesero "
                "WHERE activo = 1 AND id_mesero NOT IN (SELECT id_mesero FROM seguridad.usuario "
                "WHERE id_mesero IS NOT NULL) ORDER BY nombre")
        elif rol == "gerente":
            self.personas = self.db.query(
                "SELECT id_gerente AS id, nombre + ' ' + apellido AS nombre FROM personal.gerente "
                "WHERE id_gerente NOT IN (SELECT id_gerente FROM seguridad.usuario "
                "WHERE id_gerente IS NOT NULL) ORDER BY nombre")
        if rol in ("mesero", "gerente"):
            ctk.CTkLabel(self.extra, text=f"¿Qué {rol} va a usar este usuario?", text_color=MUTED).pack(anchor="w")
            nombres = [p.nombre for p in self.personas] or [f"(todos los {rol}s ya tienen usuario)"]
            self.combo = ctk.CTkComboBox(self.extra, values=nombres, height=40, state="readonly", corner_radius=8,
                                         border_width=0, fg_color=CHIP, button_color=CHIP)
            self.combo.set(nombres[0])
            self.combo.pack(fill="x", pady=4)
            if rol == "mesero":
                ctk.CTkLabel(self.extra, text="Si el mesero no aparece, primero el gerente lo da de alta.",
                             text_color=MUTED, font=(F, 12)).pack(anchor="w")
        elif rol == "cliente":
            ctk.CTkLabel(self.extra, text="Datos del cliente", text_color=MUTED).pack(anchor="w")
            for k, ph in [("nombre", "Nombre"), ("apellido", "Apellido"), ("email", "Correo"),
                          ("telefono", "Teléfono")]:
                e = entrada(self.extra, ph, width=400)
                e.pack(pady=3)
                self.cli[k] = e
        else:
            ctk.CTkLabel(self.extra, text="Tendrá control total del servidor (rol sysadmin).",
                         text_color=RED).pack(anchor="w")

    def crear(self):
        login, clave = self.login.get().strip().lower(), self.clave.get()
        if not LOGIN_OK.fullmatch(login):
            return self.err.configure(text="El usuario debe empezar con letra y llevar solo letras minúsculas, "
                                           "números o _ (3 a 30).")
        if len(clave) < 8:
            return self.err.configure(text="La contraseña debe tener al menos 8 caracteres.")
        id_gerente = id_mesero = cliente = None
        if self.rol in ("mesero", "gerente"):
            if not self.personas:
                return self.err.configure(text=f"No hay {self.rol}s sin usuario.")
            elegido = self.personas[[p.nombre for p in self.personas].index(self.combo.get())].id
            id_mesero = elegido if self.rol == "mesero" else None
            id_gerente = elegido if self.rol == "gerente" else None
        elif self.rol == "cliente":
            v = {k: e.get().strip() for k, e in self.cli.items()}
            if not v["nombre"] or not v["apellido"] or not v["email"]:
                return self.err.configure(text="Nombre, apellido y correo son obligatorios.")
            cliente = (v["nombre"], v["apellido"], v["telefono"] or None, v["email"])
        error = self.panel.crear_usuario(login, clave, self.rol, id_gerente, id_mesero, cliente)
        if error:
            return self.err.configure(text=error)
        messagebox.showinfo("Usuario creado", f"«{login}» ya puede iniciar sesión.")
        self.destroy()
        self.panel.ir("Usuarios")
