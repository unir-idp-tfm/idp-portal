# CLAUDE.md — idp-portal e idp-templates (Héctor · Capa B)

Contexto del proyecto para asistentes de código. Colócalo, renombrado a `CLAUDE.md`, en la raíz
de `idp-portal` y de `idp-templates`. Las secciones "Proyecto", "Decisiones cerradas" y
"Contratos entre capas" son comunes a todo el equipo.

---

## Proyecto

Trabajo Fin de Máster: **Diseño e implementación de una Internal Developer Platform (IDP)
reproducible basada en Kubernetes y Backstage** (Máster Universitario en Ingeniería de Software
y Sistemas Informáticos, UNIR).

El problema de partida: en organizaciones que trabajan con microservicios sobre Kubernetes, los
desarrolladores deben dominar demasiadas herramientas para crear, desplegar y observar un
servicio. La IDP ofrece un camino estandarizado de autoservicio que oculta la complejidad
innecesaria sin quitarles autonomía.

La plataforma debe permitir que un desarrollador:

1. cree un servicio desde una plantilla del portal,
2. lo despliegue automáticamente a partir de sus cambios en Git,
3. consulte su documentación, su estado de despliegue y sus métricas desde un único sitio,

todo ello sobre una infraestructura que pueda reconstruirse desde su código.

El trabajo se evalúa comparando ese recorrido hecho a mano con el mismo recorrido hecho con la
plataforma, midiendo tiempo, pasos manuales, tasa de éxito y acceso a la información.

### Qué NO es este proyecto

- No es una plataforma de producción: es un prototipo en un entorno controlado y de escala
  reducida, con un único clúster y pocos servicios de ejemplo.
- Quedan fuera del alcance: la operación a gran escala, la multitenencia y la alta
  disponibilidad de la plataforma.
- No se desarrollan herramientas desde cero: se integran herramientas existentes de código
  abierto y se documentan las decisiones.

---

## Decisiones cerradas (equipo, 20/09/2026; Kubernetes actualizado en el ADR-04, 22/10/2026, y entorno en el ADR-05, 02/11/2026)

No las reabras sin consultar; cada una debe quedar justificada en un ADR.

| Decisión | Elección | Motivo |
|---|---|---|
| Entorno de ejecución | **AWS Academy** (cuenta de laboratorio), región us-east-1 | Ver ADR-05 |
| Kubernetes | **Amazon EKS 1.35**, con grupo de nodos gestionado de 2 instancias t3.large; sustituye a k3d sobre EC2 | ADR-04 y ADR-05: menos operación del plano de control y más próximo a un entorno real |
| Infraestructura como código | **Terraform** | Amplio ecosistema de proveedores (AWS, Kubernetes, Helm, GitHub) |
| Agente GitOps | **Argo CD** (se descarta Flux) | Interfaz de estado y diferencias, útil para demostrar y evaluar |
| Integración continua | **GitHub Actions** + GitHub Container Registry (GHCR) | Registro propio y buena integración con los repositorios |
| Portal | **Backstage** (catálogo, plantillas, TechDocs) | Única opción de código abierto y gobierno neutral |
| Observabilidad | **Prometheus + Grafana** (`kube-prometheus-stack`) | Estándar en Kubernetes |
| Secretos | **AWS Secrets Manager** integrado con Kubernetes. **Pendiente de verificar en AWS Academy** (depende de IRSA) | Ninguna credencial en el código ni en los manifiestos |
| Metodología | Design Science Research, iteraciones de 2 semanas, esqueleto andante | Primero el flujo de entrega, después el portal |

Las credenciales temporales por OIDC para GitHub Actions y la integración de Secrets Manager
con Kubernetes dependen de poder crear un proveedor OIDC e IRSA en la cuenta, cosa que aún no se
ha comprobado (ver restricciones). No las des por disponibles hasta que estén verificadas.

### Restricciones de AWS Academy

- No se crean roles IAM: se reutilizan los del laboratorio (`LabRole` y `LabEksNodeRole`). Por
  tanto, no cabe el requisito de "rol IAM mínimo" tal como se planteó; se documenta como limitación.
- Las credenciales son temporales y caducan con la sesión del laboratorio.
- La cuenta es individual y el crédito es limitado: destruir el entorno cuando no se use. Por ahora
  solo se usa la cuenta de Josian, sin usuarios para los tres integrantes.
- `aws_s3_bucket` no funciona: una política de la organización deniega una lectura que necesita.
- Cost Explorer y AWS Budgets muestran 0 USD y la API de precios está denegada.
- Sin comprobar en esta cuenta: proveedor OIDC e IRSA, comportamiento de EKS al terminar la sesión,
  y permisos del driver EBS CSI. Verificar antes de depender de ellos.

**Impacto en el portal:** como el entorno se destruye al final de cada sesión, el PostgreSQL de
Backstage pierde sus datos (el catálogo se reconstruye desde Git, pero no los ajustes de los
usuarios) y, si cambia el nombre del balanceador, también cambian `APP_BASE_URL` y la URL de
retorno de la OAuth App de producción.

---

## Reparto del equipo

| Miembro | Capa | Responsabilidad | Objetivos |
|---|---|---|---|
| Josian | A | Infraestructura y acceso | OE3, OE8 |
| **Héctor** | B | Portal y plantillas | OE4, OE8 |
| Moisés | C | Entrega y observabilidad | OE5, OE6, OE8 |

Repositorios: `idp-infra` (Josian), `idp-portal` e `idp-templates` (Héctor), `idp-gitops`
(Moisés) y un repositorio por servicio de ejemplo: `svc-tasks-api` (antes `svc-demo`), creado
a mano por Moisés en I2, y `svc-tasks-web`, que se creará con la plantilla `nextjs-web`. Ver
`idp-gitops/docs/p5-minimum-service.md`.

---

## Alcance de Héctor

**OE4:** implementar el portal de desarrolladores con Backstage, con catálogo de software,
TechDocs y plantillas que materialicen al menos un *golden path*. De forma **opcional**, una
extensión propia en TypeScript.

**OE8 (en su capa):** acceso al portal restringido a los miembros de la organización y secretos
del portal fuera del repositorio.

### Entregable verificable

Desde Backstage, crear un servicio genera el repositorio con código inicial, `Dockerfile`,
workflow de integración continua, manifiestos, `catalog-info.yaml` y documentación, **sin editar
YAML a mano**; el componente aparece en el catálogo y su documentación se ve en TechDocs.

### El criterio que decide si la plantilla sirve

Un servicio recién creado desde el portal debe llegar hasta el clúster **sin retoques
manuales**. Si hay que tocar un fichero después de generarlo, la plantilla no está terminada:
ese es el punto que mide la evaluación (métricas M3 y M6).

---

## Tareas por repositorio

### `idp-portal` — aplicación Backstage

**I3 · Portal (semanas 8-9)**

1. Crear la aplicación con `npx @backstage/create-app` y versionarla.
2. Configurar PostgreSQL como base de datos (no SQLite: debe sobrevivir a un reinicio).
3. Dockerizar la aplicación y publicar su imagen en GHCR.
4. Preparar sus manifiestos de despliegue y entregárselos a Moisés para `idp-gitops`.
5. Configurar la integración con GitHub: token o GitHub App con permisos para crear
   repositorios.
6. Autenticación con GitHub (OAuth), importación de usuarios y equipos al catálogo, acceso
   restringido a la organización y secretos fuera del repositorio.
7. Registrar manualmente el servicio de ejemplo de Moisés en el catálogo, para comprobar que el
   descubrimiento funciona antes de automatizarlo.

**I4 · Integraciones (semanas 10-11)**

8. Plugin de Kubernetes: estado de las cargas de trabajo en la ficha del componente.
9. Plugin de Argo CD: estado de sincronización y de salud.
10. Plugin de Grafana: paneles del servicio accesibles desde su ficha (requisito del OE6).
11. TechDocs con MkDocs, publicando la documentación de cada servicio.
12. Búsqueda unificada sobre catálogo y documentación.
12b. Documentar en el `README` de `idp-templates` cómo se añade una plantilla nueva.
13. Opcional: extensión propia en TypeScript. Solo si sobra tiempo; no es obligatoria.

### `idp-templates` — plantillas de software

**I4 · Golden paths (semanas 10-11)**

14. Definir los campos de entrada de la plantilla: nombre del servicio, descripción, propietario,
    lenguaje y puerto. Pocos y con valores por defecto: cada campo extra es un paso manual más.
15. Esqueleto del servicio a partir del `svc-tasks-api` de Moisés, no inventado desde cero
    (es la referencia de la futura plantilla de *backend*; `nextjs-web` cubre la parte web).
16. Incluir las piezas que entrega Moisés: `Dockerfile`, workflow de CI, manifiestos y fragmento
    de instrumentación de métricas.
17. Generar `catalog-info.yaml` con las anotaciones acordadas: `argocd/app-name`,
    `backstage.io/kubernetes-id` y `grafana/dashboard-selector`.
18. Generar la documentación inicial con `mkdocs.yml` y `docs/index.md`.
19. Acciones de la plantilla: crear el repositorio en GitHub, registrar el componente en el
    catálogo y abrir un *pull request* en `idp-gitops` con los manifiestos del nuevo servicio,
    siguiendo su estructura `apps/<servicio>/`.
20. Documentar en el `README` cómo se añade una plantilla nueva.
21. Probar el ciclo completo: crear un servicio desde cero y comprobar que responde en el
    clúster sin intervención.

**I6-I7 · Evaluación y cierre (semanas 14-18)**

22. Construir el instrumento de medida: script que recoge las siete marcas de tiempo del
    protocolo, sonda que detecta la primera respuesta correcta del servicio, fichero de datos
    por ejecución y listas de comprobación de M3, M6 y M7. Ensayarlo con el servicio del
    esqueleto andante y acordar el formato con Moisés desde la iteración I2.
22b. Ejecutar el escenario de evaluación por los dos procedimientos y registrar las métricas.
23. Redactar los apartados del capítulo 4 sobre el portal, las plantillas y la documentación.
24. Documentar las dificultades encontradas y dejar los repositorios reproducibles.

---

## Contratos entre capas

Lo que **Héctor publica**:

- Para Moisés: campos de entrada de la plantilla y qué ficheros genera, con sus rutas.
- Para Josian: espacio de nombres y credenciales que necesitan Backstage y su PostgreSQL, y el
  token o GitHub App con el que el portal crea repositorios.

Lo que **Héctor recibe**:

- De Moisés: estructura de `idp-gitops` (`apps/<servicio>/…`), formato del *commit* de
  actualización de imagen, patrón de nombre de la Application de Argo CD, puerto y ruta de
  métricas (`/metrics`), etiquetas obligatorias y las anotaciones de `catalog-info.yaml`.
- De Josian: mecanismo de acceso al clúster y kubeconfig, convención de espacios de nombres
  (`svc-<nombre>`), dominio base de Ingress (`*.idp.<dominio>`), URL de Argo CD y el
  `imagePullSecret` de GHCR.

---

## Convenciones de trabajo

- **Idioma:** código, nombres de recursos y comentarios en inglés; documentación y ADR en
  español.
- **Backstage es un marco, no un producto:** la aplicación generada se versiona entera y se
  personaliza con plugins; no se parchean sus dependencias a mano.
- **Versiones:** el nuevo sistema de *frontend* es el predeterminado desde la versión 1.49.0.
  Buena parte de los tutoriales describe la arquitectura anterior, así que comprueba la
  compatibilidad de cada plugin antes de integrarlo, y fija las versiones en `package.json`.
- **Secretos:** nunca en el repositorio. El `app-config.yaml` referencia variables de entorno;
  los valores los gestiona la infraestructura.
- **Plantillas:** cualquier cambio en la estructura que generan se acuerda antes con Moisés; es
  contrato compartido, no detalle interno.
- **ADR de Héctor:** Backstage como portal (ADR-01), proveedor de autenticación (ADR-16),
  alcance de TechDocs (ADR-17), motor de búsqueda (ADR-18) y una plantilla por lenguaje frente a
  una parametrizada (ADR-19, en `idp-templates`). Índice común en `idp-gitops/docs/adr/README.md`.
- **Commits:** mensajes descriptivos, en inglés, con prefijo de ámbito
  (`feat(catalog): ...`, `chore(templates): ...`).

---

## Orden y dependencias

```
I0 Análisis y diseño    (1-3)   requisitos, arquitectura, ADR
I1 Infraestructura      (4-5)   Josian: clúster y Argo CD
I2 Esqueleto andante    (6-7)   Moisés: CI + GitOps con svc-tasks-api
I3 Portal               (8-9)   ← Héctor
I4 Golden paths        (10-11)  ← Héctor, con las piezas de Moisés
I5 Observabilidad      (12-13)  Moisés + Josian
I6 Evaluación          (14-15)  los tres
I7 Cierre              (16-18)  los tres
```

Héctor empieza el último, y es deliberado: la metodología construye primero el flujo de entrega
y después el portal, para abordar antes el mayor riesgo técnico. Escribir la plantilla antes de
que exista `svc-tasks-api` significa generar ficheros contra un contrato que todavía no existe.

Mientras tanto, en I0-I2 hay trabajo útil: prototipar Backstage en local para conocer la
herramienta, redactar las historias de usuario del OE4 y acordar con Moisés el contenido exacto
de `catalog-info.yaml`.

### Riesgo principal

El *scaffolder* necesita permisos amplios de GitHub para crear repositorios y abrir *pull
requests* en `idp-gitops`. Resolver pronto si se usa un token de grano fino o una GitHub App, y
no dejarlo para la semana 10.

---

## Tus tarjetas en Trello

Tablero *IDP basada en Kubernetes y Backstage*:

| Tarjeta | Estado | Tareas |
|---|---|---|
| B1 · Despliegue de Backstage en el clúster | En curso | 1 a 4. Pendientes: desplegar con Helm por el ingress y fijar la versión de Backstage |
| B2 · Autenticación con GitHub y acceso al portal | Hecha | 6 |
| B3 · Catálogo de software y descriptores | Pendiente | 7 y 17 |
| B4 · TechDocs: documentación como código | Pendiente | 11 y 18 |
| B5 · Plantilla del golden path (scaffolder) | En curso | 5, 14, 15, 16, 19, 21 y el README de la tarea 12b |
| B6 · Integraciones en la ficha del servicio | Pendiente | 8, 9, 10 y 13 |
| B7 · Búsqueda unificada en el portal | Pendiente | 12 |
| E1 · Script de medición y sonda del servicio | Pendiente | 22 |
| M1 · Redacción de la parte B en la memoria | Pendiente | 23 y 24 |
| P2 · Estado de los repositorios | Hecha | Trabajo previo |

B1 bloquea a B3, B4 y B6: hasta que el portal no corra en el clúster, no hay dónde probar las
integraciones.

---

## Antes de actuar, pregunta

- Si hay que cambiar la estructura de ficheros que genera la plantilla: es contrato con Moisés.
- Si la solución pasa por que el portal escriba directamente en el clúster: el despliegue va por
  Git y Argo CD, siempre.
- Si aparece la necesidad de desarrollar un plugin propio para algo que ya resuelve un plugin
  existente: la extensión propia es opcional y no debe comerse el tiempo de lo obligatorio.
- Si hay que tocar `idp-infra` o `idp-gitops`: son de otros responsables; lo que corresponde es
  acordar el contrato, no editar su repositorio.
