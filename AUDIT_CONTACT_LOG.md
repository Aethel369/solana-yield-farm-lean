# AUDIT_CONTACT_LOG — registro de envío y respuesta del paquete de auditoría

Este registro documenta cuándo y con qué paquete se inició el contacto con el auditor. Lo
mantiene el titular del proyecto. El agente que prepara el repositorio no tiene buzón de correo ni
credenciales para enviar el paquete por su cuenta; por eso la primera fila dice **no enviado** y no
se inventa ninguna fecha de envío/respuesta.

| Fecha (UTC/CST) | Destinatario | Paquete enviado | Estado / respuesta |
|---|---|---|---|
| 2026-12-16 | (pendiente de elegir: p. ej. OtterSec) | `AUDIT_PACKAGE.md` + `AUDIT_CONTRACT_SCOPE.md` del tag firmado `audit-2` (commit/tree en el mensaje del tag; binario 20 672 bytes SHA-256 `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`) | **Preparado, NO enviado todavía.** El envío lo hace el titular desde su canal (email/formulario); registrar aquí fecha real, destinatario y acuse/respuesta. |

## Qué incluir en el correo de primer contacto

* Repo y tag firmado `audit-2`: `git verify-tag audit-2` (clave `24E8C29A7E978F0EA73CF72DA346CE966D59115D`,
  huella pública en `gh gpg-key list`; el mensaje firmado del tag incluye commit, árbol, tar/tgz y
  hash del binario).
* `AUDIT_PACKAGE.md` (evidencia: binario/hash, comandos, teoremas y axiomas, gaps, 18 vectores,
  decisión whitelist).
* `AUDIT_CONTRACT_SCOPE.md` (alcance en 7 puntos, gaps conocidos aceptados, entregables,
  criterio de cierre 4.1, fuera de alcance).
* Petición: propuesta de alcance/plazo/precio y confirmación de que los *known gaps* de la
  sección 3 se aceptan como limitaciones de alcance.
* Aclaración: `scripts/finalize.sh --execute` está bloqueado por `AUDIT_CLEARED` y no se ejecutará
  hasta el go del auditor.

## Qué registrar cuando haya respuesta

1. Fecha de respuesta y nombre/firma del auditor; versión del informe (PDF/enlace).
2. Hallazgos por severidad (crítico/alto/medio/bajo/informativo) y su estado (abierto/corregido).
3. Si hay correcciones: nuevo commit, nuevo tag `audit-3` (con su `reproduce.sh --long`) y fecha de
   re-auditoría; no reutilizar `audit-2`.
4. Sólo tras el go: crear `AUDIT_CLEARED` (fecha, auditor, tag/commit, hash del binario) y seguir
   `MAINNET_CHECKLIST.md`.
