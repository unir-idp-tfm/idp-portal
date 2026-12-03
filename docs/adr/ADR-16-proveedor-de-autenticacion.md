# ADR-16: Proveedor de autenticación del portal

**Estado:** Aceptado  
**Fecha:** 2026-11-05  
**Actualizado:** 2026-12-03 (aceptado; la integración usa la GitHub App del portal, ver apartado 7)  
**Responsable:** Héctor López  
**Proyecto:** Internal Developer Platform (IDP)  
**Fase:** Implementación

## 1. Contexto

El portal de desarrolladores (Backstage) es el punto de entrada de la plataforma: desde él se
crean servicios, se consulta el catálogo y se lee la documentación. El OE8 exige que el acceso
quede restringido a los miembros de la organización y que ningún secreto del portal se guarde
en el repositorio.

Una aplicación recién creada con `@backstage/create-app` solo permite entrar como invitado
(_guest_): cualquiera que llegue a la URL accede sin identificarse. Además, Backstage necesita
asociar cada sesión a una entidad `User` del catálogo, porque esa entidad determina de qué
componentes es propietaria la persona y qué equipos aparecen en los formularios de las
plantillas (campo `OwnerPicker`).

Los tres integrantes y todos los repositorios de la plataforma ya están en la organización de
GitHub `unir-idp-tfm`, que es además donde el portal crea los repositorios `svc-*`.

## 2. Alternativas consideradas

### Alternativa A. Acceso como invitado

**Descripción:** mantener el proveedor `guest` que trae la aplicación por defecto.

**Ventajas:**

- No requiere configuración ni credenciales.

**Desventajas:**

- No hay identidad verificada: cualquiera con acceso a la URL entra al portal.
- Todos los usuarios comparten la misma entidad, así que la propiedad de los componentes no
  significa nada. Incumple el OE8.

### Alternativa B. OAuth de GitHub con usuarios declarados a mano

**Descripción:** inicio de sesión con una OAuth App de GitHub y un fichero `org.yaml` en el
repositorio con una entidad `User` por integrante.

**Ventajas:**

- Identidad verificada por GitHub.
- No necesita permisos adicionales sobre la organización.

**Desventajas:**

- Cada alta o baja exige editar el fichero, y es fácil que se desincronice de la organización.
- Los equipos también se mantienen a mano.

### Alternativa C. OAuth de GitHub con usuarios y equipos importados de la organización

**Descripción:** inicio de sesión con GitHub y el módulo
`@backstage/plugin-catalog-backend-module-github-org`, que importa periódicamente los miembros y
los equipos de `unir-idp-tfm` al catálogo. Solo puede entrar quien tenga una entidad `User`, es
decir, quien sea miembro de la organización.

**Ventajas:**

- La organización de GitHub es la única fuente de verdad de quién tiene acceso.
- Los equipos de GitHub se convierten en grupos del catálogo y pueden ser propietarios de
  componentes.
- No añade ningún componente que operar en el clúster.

**Desventajas:**

- El token de la integración necesita permiso de lectura sobre la organización.
- Las altas y bajas se reflejan con el retraso de la sincronización periódica.

### Alternativa D. Proveedor de identidad propio (OIDC)

**Descripción:** desplegar un proveedor de identidad, por ejemplo Keycloak, y conectarlo a
Backstage por OIDC.

**Ventajas:**

- Independiente de GitHub y con control total de usuarios y grupos.

**Desventajas:**

- Es un componente más que desplegar, operar y respaldar, y el entorno se destruye en cada
  sesión (ADR-05).
- Duplica una identidad que el equipo ya tiene en GitHub, donde vive todo el flujo de trabajo.

## 3. Decisión

Se adopta la **alternativa C**: inicio de sesión con GitHub y usuarios y equipos importados de la
organización `unir-idp-tfm`.

La configuración se apoya en tres piezas:

1. **Proveedor `github`** del backend de autenticación, con una OAuth App por entorno: una para
   desarrollo local (`http://localhost:7007/api/auth/github/handler/frame`) y otra para el
   clúster (`<APP_BASE_URL>/api/auth/github/handler/frame`).
2. **Resolver `userIdMatchingUserEntityAnnotation`**, que asocia la sesión a la entidad cuya
   anotación `github.com/user-id` coincide con el identificador inmutable del usuario en GitHub.
   Se prefiere al resolver por nombre de usuario porque los nombres de GitHub pueden cambiar y
   reasignarse. Se fija `dangerouslyAllowSignInWithoutUserInCatalog: false`, de modo que quien no
   está en el catálogo no puede entrar.
3. **Proveedor de entidades `githubOrg`**, que sincroniza cada 30 minutos los miembros y
   equipos de la organización y les añade esa anotación.

Se eliminan el proveedor de invitado (configuración y módulo del backend) y el fichero
`examples/org.yaml` con los usuarios escritos a mano.

Las credenciales (`AUTH_GITHUB_CLIENT_ID`, `AUTH_GITHUB_CLIENT_SECRET` y `GITHUB_TOKEN`) se leen
de variables de entorno: en local desde un `.env` excluido del repositorio, y en el clúster
desde el mecanismo de secretos que se acuerde con `idp-infra`.

## 4. Consecuencias

### Consecuencias positivas

- Solo los miembros de la organización pueden iniciar sesión en el portal (OE8).
- Las altas y bajas de acceso se gestionan en un único sitio: la organización de GitHub.
- El catálogo conoce a los usuarios y equipos reales, y el campo de propietario de las plantillas
  ofrece esas opciones.
- No se despliega ningún componente adicional.

### Consecuencias negativas y compromisos

- El `GITHUB_TOKEN` del portal necesita el permiso `read:org` (o _Members: read_ si se usa un
  token de grano fino o una GitHub App). Sin él no se importa ningún usuario y nadie puede
  iniciar sesión.
- Un miembro nuevo tarda hasta 30 minutos en poder entrar, y uno retirado de la organización
  desaparece del catálogo en la siguiente sincronización, aunque su sesión abierta sigue siendo
  válida hasta que caduca.
- El portal depende de la disponibilidad de GitHub para el inicio de sesión.
- Hay que mantener una OAuth App por entorno. Como el entorno de AWS Academy se destruye en cada
  sesión, si cambia la URL pública del portal hay que actualizar la URL de retorno de la OAuth App
  de producción.

## 5. Validación prevista

1. Un miembro de `unir-idp-tfm` inicia sesión con GitHub y el portal muestra su entidad `User`.
2. Una cuenta de GitHub ajena a la organización no puede iniciar sesión.
3. La pantalla de inicio de sesión no ofrece la opción de invitado.
4. El catálogo contiene los usuarios y equipos de la organización con la anotación
   `github.com/user-id`.
5. Al retirar a un usuario de la organización, su entidad desaparece del catálogo tras la
   siguiente sincronización.
6. El repositorio no contiene ninguna credencial: `.env` está excluido en `.gitignore` y la
   configuración solo referencia variables de entorno.

## 6. Relación con el TFM

- **OE8:** acceso al portal restringido a la organización y secretos fuera del repositorio.
- **OE4:** portal de desarrolladores con catálogo de software.
- **Tarea 6** de la capa B y tarjeta **B2** del tablero.
- Apartado **3.3.3** de la memoria (registros de decisiones) y **Anexo B**.

## 7. Revisiones

### Revisión del 3 de diciembre de 2026 (tarjeta INF-09)

La decisión no cambia, pero dos piezas de la configuración sí:

- **Integración con GitHub:** desde el 10 de noviembre de 2026 (tarjeta B5) el portal no usa
  `GITHUB_TOKEN`, sino la GitHub App `unir-idp-tfm-portal`, con el permiso de organización
  _Members: read_. Es la misma App con la que el _scaffolder_ crea repositorios, y sus tokens de
  instalación son de corta duración.
- **Secretos en el clúster:** el mecanismo pendiente de acordar con `idp-infra` es el del ADR-15:
  las credenciales de la OAuth App y de la GitHub App están en AWS Secrets Manager y Terraform
  crea con ellas los Secrets del portal.

Se acepta porque está en uso: solo los miembros de `unir-idp-tfm` inician sesión en el portal
desplegado (tarjeta B2).
