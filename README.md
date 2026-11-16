# 🍯 Honeypot SSH con Cowrie en Ubuntu Server 24.04

Práctica de laboratorio en la que se despliega un **honeypot SSH** (trampa SSH) con [Cowrie](https://github.com/cowrie/cowrie) sobre Docker, en una red aislada de VirtualBox. El SSH real del servidor se mueve a otro puerto y el puerto 22 se redirige a la "terminal falsa", de forma que cualquier atacante que intente acceder cae en el honeypot, donde se registran sus credenciales e intentos.

> ⚠️ **Aviso:** todo el trabajo se ha realizado en un entorno de pruebas aislado. No expongas un honeypot ni estas configuraciones a Internet sin entender los riesgos y sin un aislamiento adecuado.

---

## 📌 Objetivos

- Preparar un entorno de pruebas con dos máquinas virtuales en una red NAT aislada.
- Desplegar Cowrie en un contenedor Docker.
- Redirigir el puerto 22 al honeypot y mover el SSH real a otro puerto.
- Simular un intento de intrusión desde Kali Linux y analizar lo que registra el honeypot.

---

## 🧱 Arquitectura del laboratorio

```
┌──────────────────────┐        Red NAT aislada "Redprueba" (10.0.2.0/24)        ┌──────────────────────────────┐
│  Kali Linux (atacante)│ ─────────────────────────────────────────────────────▶ │ Ubuntu Server 24.04 (víctima) │
│  10.0.2.4             │   ssh -p 22 usuario@10.0.2.3                           │  10.0.2.3                     │
└──────────────────────┘                                                         │  - Puerto 22   → Cowrie (honeypot)
                                                                                 │  - Puerto 3456 → SSH real     │
                                                                                 └──────────────────────────────┘
```

---

## 🛠️ Requisitos

- PC con **8 GB de RAM** mínimo (16 GB recomendado) y unos **40 GB libres**.
- [VirtualBox](https://www.virtualbox.org/) o VMware Workstation Player.
- ISO de **Ubuntu Server 24.04**, que será el honeypot.
- Máquina virtual de **Kali Linux** (la "VirtualBox VM" prefabricada desde [kali.org](https://www.kali.org/)), que será el atacante.

---

## 🚀 Desarrollo paso a paso

### 1. Crear la red aislada en VirtualBox

1. Ir a `Archivo → Herramientas → Red`.
2. En la pestaña **Redes NAT**, pulsar **Crear**. Se añade una red con DHCP y rango por defecto (`10.0.2.0/24`).
3. Renombrarla (en este caso `Redprueba`).
4. En la configuración de **ambas máquinas** (Kali y UbuntuServer), en `Red → Adaptador 1`, seleccionar **Conectar a: Red NAT** y **Nombre: Redprueba**.

### 2. Preparar el servidor Ubuntu

Iniciar sesión con un usuario con privilegios de administrador y actualizar el sistema:

```bash
sudo apt update && sudo apt upgrade -y
```

Instalar el servidor SSH (si no estaba instalado):

```bash
sudo apt install openssh-server
```

Consultar la IP del servidor, que se usará más adelante para el ataque:

```bash
ip a
```

En este laboratorio la IP obtenida fue `10.0.2.3`.

### 3. Cambiar el puerto del SSH real

Para que los intrusos caigan en la terminal falsa y no en el SSH verdadero, se cambia el puerto de SSH. Editar el fichero:

```bash
sudo nano /etc/ssh/sshd_config
```

Descomentar la línea `Port` y asignarle un puerto distinto de 22. En este caso se usa el **3456**:

```
Port 3456
```

Después, en Ubuntu 24.04 el socket `ssh.socket` es el que escucha el puerto y hace que se ignore el cambio de `Port`, por lo que hay que desactivarlo y reiniciar el servicio:

```bash
sudo systemctl disable --now ssh.socket
sudo systemctl restart ssh
sudo systemctl status ssh
```

El estado debe mostrar `active (running)` y el log debe indicar que escucha en el puerto `3456`.

### 4. Instalar Docker y Docker Compose

```bash
sudo apt install docker.io docker-compose-v2 -y
sudo systemctl enable --now docker
```

Comprobar las versiones instaladas:

```bash
sudo docker --version
sudo docker compose version
```

### 5. Preparar la carpeta de logs de Cowrie

Cowrie escribe sus registros como el usuario con UID/GID `999`, que es el que usa el contenedor. Sin estos permisos no podría escribir los logs en el volumen compartido:

```bash
mkdir -p ~/cowrie/log
sudo chown -R 999:999 ~/cowrie/log
```

### 6. Lanzar el honeypot Cowrie

```bash
sudo docker run -d --name cowrie \
  -p 22:2222 \
  -v ~/cowrie/log:/cowrie/cowrie-git/var/log/cowrie \
  cowrie/cowrie:latest
```

Explicación de los parámetros:

| Parámetro | Función |
|-----------|---------|
| `-d` | Ejecuta el contenedor en segundo plano |
| `--name cowrie` | Nombre del contenedor |
| `-p 22:2222` | Redirige el puerto 22 del servidor al 2222 interno de Cowrie |
| `-v ~/cowrie/log:...` | Monta la carpeta de logs para conservar los registros |

Verificar que el contenedor está en marcha y que el puerto está redirigido:

```bash
sudo docker ps
```

En la columna `PORTS` debe aparecer `0.0.0.0:22->2222/tcp`.

Revisar los logs de arranque:

```bash
sudo docker logs cowrie
```

El honeypot está listo cuando aparece el mensaje **`Ready to accept SSH connections`**.

### 7. Atacar el honeypot desde Kali

Comprobar la IP de Kali dentro de la red aislada (debe estar en el rango `10.0.2.0/24`):

```bash
ip a
```

Conectarse al servidor por el puerto 22, que en realidad lleva al honeypot:

```bash
ssh -p 22 usuario@10.0.2.3
```

Al aceptar la huella digital e introducir la contraseña, el prompt muestra `usuario@svr04:~$` en lugar de `serverusuario`, lo que confirma que se está dentro del **honeypot** y no en el SSH real.

Dentro de la terminal falsa se ejecutan comandos de reconocimiento habituales:

```bash
ls
whoami    # devuelve "usuario" (simulado)
id        # devuelve un uid/gid inventado (3921)
```

Todo es simulado, pero Cowrie registra cada comando.

### 8. Analizar lo registrado en el servidor

Desde el servidor se pueden consultar los eventos registrados:

```bash
sudo docker logs cowrie
```

Los registros muestran:

- La **IP del atacante** (`10.0.2.4`).
- Las **credenciales** utilizadas (`usuario/usuario`, marcadas como `login attempt [usuario/usuario] succeeded`).
- Cada **comando ejecutado** (`CMD: ls`, `CMD: whoami`, `CMD: id`).

Los logs también quedan guardados en la carpeta `~/cowrie/log`.

---

## 📊 Resultados

- ✅ El SSH real queda escuchando en el puerto **3456**.
- ✅ El puerto **22** redirige al honeypot Cowrie.
- ✅ El atacante accede a una terminal falsa y ejecuta comandos que no afectan al sistema real.
- ✅ El honeypot registra la IP de origen, las credenciales usadas y todos los comandos introducidos.

---

## 📁 Estructura del repositorio

```
honeypot-ssh-cowrie/
├── README.md              # Este documento
├── docs/
│   └── Honeypot-shh.pdf   # Documento original de la práctica
└── img/                   # Capturas de pantalla de cada paso
```

---

## 📚 Referencias

- [Cowrie – GitHub](https://github.com/cowrie/cowrie)
- [Kali Linux](https://www.kali.org/)
- [Ubuntu Server](https://ubuntu.com/download/server)
- [VirtualBox](https://www.virtualbox.org/)

---

## 👤 Autor

Trabajo realizado como práctica de seguridad informática en un entorno de laboratorio.

## 📄 Licencia

Documentación bajo licencia [MIT](LICENSE) (o la que elijas). Cowrie se distribuye bajo su propia licencia.
