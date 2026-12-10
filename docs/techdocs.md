# TechDocs

La documentación de cada componente vive en su propio repositorio (`mkdocs.yml` y `docs/`) y
se publica en un _bucket_ de S3, desde donde la sirve el portal. El portal no genera
documentación en producción: solo la lee.

```text
push a main (docs/**, mkdocs.yml)
  └─► GitHub Actions: techdocs-cli generate   (MkDocs + mkdocs-techdocs-core)
      └─► techdocs-cli publish  ──►  s3://<bucket>/default/component/<nombre>/
                                          ▲
Backstage (techdocs.builder: external) ───┘ lee y muestra la pestaña "Docs"
```

## Qué necesita un repositorio

1. La anotación `backstage.io/techdocs-ref: dir:.` en `catalog-info.yaml`.
2. Un `mkdocs.yml` con el plugin `techdocs-core` y la carpeta `docs/` con `index.md`.
3. Un workflow que genere y publique la documentación. Los servicios creados desde la
   plantilla lo traen de serie (trabajo `docs` de `ci.yml`); este repositorio usa
   `.github/workflows/techdocs.yml`.

La entidad que se pasa a `techdocs-cli publish` debe coincidir con la del catálogo:
`default/Component/<metadata.name>`.

## Configuración de cada repositorio en GitHub

La organización está en el plan Free: las variables y los secretos **de organización no
llegan a los repositorios privados**. Por eso todo va en cada repositorio.

| Nombre                                                            | Tipo     | Valor                                                               | Quién lo pone                                              |
| ----------------------------------------------------------------- | -------- | ------------------------------------------------------------------- | ---------------------------------------------------------- |
| `TECHDOCS_S3_BUCKET`                                              | Variable | Nombre del _bucket_ (`tfm-idp-techdocs-<cuenta>`, Anexo C, C.11)    | La plantilla al crear el repositorio, y el script de abajo |
| `AWS_REGION`                                                      | Variable | `us-east-1` (valor por defecto si no existe)                        | Nadie: basta el valor por defecto                          |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Secretos | Credenciales de la sesión del laboratorio de la cuenta del _bucket_ | El script de abajo, al empezar cada sesión                 |
| `TECHDOCS_AWS_ROLE_ARN`                                           | Variable | Rol asumible por OIDC; AWS Academy no permite crearlo               | Nadie, por ahora                                           |

Si `TECHDOCS_S3_BUCKET` no existe, el workflow genera la documentación pero no la publica, y
lo indica con un aviso. En los _pull requests_ solo se genera, para comprobar que compila.

### Al empezar cada sesión del laboratorio

Las credenciales de AWS Academy caducan al cerrar la sesión. Con las de la sesión nueva en
`~/.aws/credentials` (las de la cuenta que ejecuta el clúster, que es la del _bucket_):

```sh
scripts/techdocs-credentials.sh --dry-run   # lista los repositorios, sin cambiar nada
scripts/techdocs-credentials.sh             # carga la variable y los tres secretos
```

El script busca los repositorios de la organización con `mkdocs.yml` en la raíz,
comprueba que el _bucket_ está en la cuenta de las credenciales y les pone
`TECHDOCS_S3_BUCKET` y los secretos `AWS_*`. Los valores se pasan a `gh` por la entrada
estándar: no aparecen en ninguna salida. Para limitarlo a algunos repositorios, se pasan sus
nombres (`scripts/techdocs-credentials.sh idp-portal svc-tasks-api`).

La documentación se publica en el siguiente _push_ a `main`. Para publicarla ya:

- `idp-portal`: `gh workflow run techdocs.yml --repo unir-idp-tfm/idp-portal`.
- `svc-<nombre>`: repetir el trabajo **Documentación (TechDocs)** de su última CI
  (`gh run rerun <run-id> --repo unir-idp-tfm/svc-<nombre> --job <job-id>`), que no vuelve a
  construir la imagen.

## Configuración del portal

En `app-config.production.yaml`:

```yaml
techdocs:
  builder: 'external'
  publisher:
    type: 'awsS3'
    awsS3:
      bucketName: ${TECHDOCS_S3_BUCKET}
      region: ${AWS_REGION}
```

El _pod_ necesita permiso de lectura (`s3:ListBucket`, `s3:GetObject`) sobre el _bucket_.
Las credenciales no aparecen en la configuración: el SDK de AWS usa su cadena por defecto
(identidad del _pod_, IRSA, rol del nodo o variables `AWS_*` inyectadas desde un `Secret`).

## Problemas habituales

| Síntoma                                                      | Causa probable                                                                                 |
| ------------------------------------------------------------ | ---------------------------------------------------------------------------------------------- |
| La ficha no muestra la pestaña _Docs_                        | Falta la anotación `backstage.io/techdocs-ref`                                                 |
| _Docs_ muestra "documentation not found"                     | El workflow no ha publicado todavía, o la entidad de `publish` no coincide con la del catálogo |
| La CI avisa de que `TECHDOCS_S3_BUCKET` no existe            | Repositorio creado antes de que la plantilla pusiera la variable: ejecutar el script           |
| El workflow falla en _Publish_ con `ExpiredToken`            | Han caducado las credenciales del laboratorio: ejecutar `scripts/techdocs-credentials.sh`      |
| El portal registra errores de acceso al _bucket_ al arrancar | El _pod_ no tiene permiso de lectura o falta `TECHDOCS_S3_BUCKET`                              |
