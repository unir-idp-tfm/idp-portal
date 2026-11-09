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

## Configuración de la organización en GitHub

| Nombre                                                            | Tipo     | Valor                                                                   |
| ----------------------------------------------------------------- | -------- | ----------------------------------------------------------------------- |
| `TECHDOCS_S3_BUCKET`                                              | Variable | Nombre del _bucket_                                                     |
| `AWS_REGION`                                                      | Variable | `us-east-1` (valor por defecto si no existe)                            |
| `TECHDOCS_AWS_ROLE_ARN`                                           | Variable | Rol asumible por OIDC con escritura en el _bucket_ (opción preferida)   |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Secretos | Alternativa si no hay rol OIDC: credenciales temporales del laboratorio |

Si `TECHDOCS_S3_BUCKET` no existe, el workflow genera la documentación pero no la publica, y
lo indica con un aviso. En los _pull requests_ solo se genera, para comprobar que compila.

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
| El workflow falla en _Publish_ con `ExpiredToken`            | Han caducado las credenciales del laboratorio: actualizar los secretos `AWS_*`                 |
| El portal registra errores de acceso al _bucket_ al arrancar | El _pod_ no tiene permiso de lectura o falta `TECHDOCS_S3_BUCKET`                              |
