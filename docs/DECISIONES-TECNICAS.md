# Decisiones técnicas — $imple

> Cosas ya decididas. **Este documento manda sobre todos los demás.**
> Una decisión solo se cambia con una nueva entrada (D-0xx) que diga cuál reemplaza.

Última revisión: 2026-12-22 (Crashlytics, D-040).

---

### D-001 — Orden de prioridad de los documentos
Si dos documentos se contradicen, gana el primero de esta lista:
1. `docs/DECISIONES-TECNICAS.md`
2. Las respuestas ya dadas en `docs/PENDIENTES-A-DEFINIR.md`
3. `docs/ESPECIFICACION-PRODUCTO.md`
4. `PROYECTO_REGLAS.md` (histórico, absorbido por la Especificación)

### D-002 — Un chat por tarea
Cada tarea de la tabla de `CLAUDE.md` se hace en su propio chat. Un chat no empieza la tarea siguiente. Al terminar deja: "Tarea terminada", un resumen y el mensaje para abrir el chat siguiente.

### D-003 — Identificadores técnicos fijos
No se cambian: paquete Flutter `gastos_simple`, app id / namespace `com.migueld.gastossimple`, Firebase, producto de compra `simple_pro_lifetime`. El nombre público es `$imple`.

### D-004 — Base de datos local y migraciones
- SQLite con `sqflite`, archivo `simple_wallet.db`. **Versión actual: 17** (`lib/database/database_helper.dart`).
- Historia: 12 = cuotas en deudas · 13 = `is_secret` y `anchor_day` en pagos fijos · 14 = cuotas en pagos fijos · 15 = total del plan · 16 = montos redondeados a centavos · 17 = Reto 365 (D-039).
- Cada paso de migración va en su propio `_tryExecute`, y tiene que poder correr **dos veces sin romper nada** (porque no sabemos con certeza qué versión tiene la 1.1.8 publicada, ver P-01).
- La versión **nunca baja**. Toda columna nueva se agrega también en `_createDB`.
- Nunca se borra la base de datos del usuario.

### D-005 — Dinero
Los montos se guardan como `REAL`, pero: toda escritura pasa por `Money.round` (centavos), toda suma usa `Money.round` o `Money.sum`, y las comparaciones contra cero usan `Money.isZero` / `toCents`. Prohibido comparar montos con `==` o con porcentajes (`progress >= 0.999`).

### D-006 — Números de versión para Play
Play ya tiene **1.1.8 (14)**. El repo dice `1.1.4+10` (`pubspec.yaml` y `android/app/build.gradle`). La próxima publicación tiene que ser **como mínimo 1.1.9 (15)**. Se corrige en el chat 06 (publicación), en los dos archivos a la vez.
**Hecho en el chat 06:** los dos archivos dicen `1.1.9+15` (D-025).

### D-007 — Navegación
Solo `GeneralFlowService` y `TransactionFlowService` para ir entre pantallas principales. Rutas en `lib/core/router/app_router.dart`.

### D-008 — Idiomas
Sistema propio `AppTranslations` (`lib/core/i18n/`), español e inglés. **No** se usa el `gen-l10n` de Flutter. Todo texto nuevo va en las dos lenguas.

### D-009 — Estado y dependencias
`provider` para estado; `AppState` es la fuente del modo Pro. No se agregan paquetes nuevos sin anotarlo acá.

### D-010 — Calidad mínima para subir código
Antes de cada push: `flutter analyze` sin problemas y `flutter test` todo en verde. Al 2026-10-05 (D-027): analyze limpio, 195 tests pasan. Chat 07 (D-030): 204. Chat 08 (D-033): 223. Chat 09 (D-034): 228.

### D-011 — Git seguro
Prohibido `git reset --hard`, `git clean` y cambiar de rama con cambios sin commit (el 2 oct 2026 eso borró trabajo, incluido el código exacto de la 1.1.8). Commits chicos y descriptivos. Rama de trabajo: `feature/mejoras-sesion`; desde el chat 06 `main` sigue a esa rama (D-026).

### D-012 — Cada versión publicada queda marcada
Cuando se publica en Play se crea un tag `vX.Y.Z+N` en el commit exacto que se compiló. Así no vuelve a pasar lo de la 1.1.8 (no se sabe de qué código salió).

### D-013 — Pantallas ocultas
Proyección del mes y Análisis mensual quedan ocultas (Especificación, sección 4): conservan su archivo, su ruta (`/prediction`, `/monthly_analysis`) y su acción en `ActionController` / `GeneralFlowService`, pero ningún menú ni botón las abre. Para volver a mostrarlas alcanza con agregar la entrada en el menú.

### D-014 — Tests con base de datos real
Para probar los flujos del núcleo se agregó `sqflite_common_ffi` **solo en `dev_dependencies`** (no va dentro de la app). Los tests usan una base SQLite en memoria:
`sqfliteFfiInit(); databaseFactory = databaseFactoryFfi; DatabaseHelper.pathOverride = inMemoryDatabasePath;` y `DatabaseHelper.resetForTesting()` antes de cada test.
`pathOverride` y `resetForTesting` están marcados `@visibleForTesting`: la app nunca los usa. Ejemplos: `test/transaction_flows_test.dart` y `test/transaction_screens_test.dart`.

### D-015 — Cambiar el monto de un plan de cuotas
Al cambiar el monto de la cuota en Pagos fijos, el total del plan pasa a ser **cuota nueva × total de cuotas** (`updateRecurringAmount`). Si quedaba el total viejo, la última cuota (que absorbe el redondeo) salía con cualquier monto, hasta negativo.

### D-016 — Una sola forma de sumar los números de las pantallas
Inicio, carga rápida, Movimientos, Estadísticas y "Podés gastar hoy" suman **con el mismo código en Dart** sobre la lista de movimientos de la sección (normal o Bóveda):
- Ingresos, gastos y saldo: `MonthlyFinanceService.calculateIncome / calculateExpenses / calculateBalance` (el saldo también se redondea a centavos).
- Corte de mes: `MonthlyFinanceService.filterTransactionsForMonth` (Estadísticas lo usa igual que el inicio).
- Por categoría y por mes: `StatsService`.
- El saldo de la carga rápida (`DashboardController.getBalance`) ya **no** usa el `SUM` de SQL: ese `SUM` no contaba tipos escritos distinto (por ejemplo `Gasto`) que el resto de la app sí cuenta como gasto.
- Un tipo que no es ingreso cuenta como gasto en todos lados (`Transaction.normalizeType`).
- Deudas: el total pendiente, el orden de Avalancha / Bola de nieve y la deuda prioritaria salen de `DebtMath` (`lib/features/debts/utils/debt_math.dart`). Una deuda pagada de más cuenta 0 (no descuenta de las otras) y "pagada" es siempre `Debt.isPaid` (centavos), nunca `progress >= 0.999`.
- "Podés gastar hoy": límite diario y "te queda hoy" a centavos; la última cuota pendiente usa su monto real (`InstallmentPlan.amountFor`).
Tests: `test/numbers_test.dart` (con base en memoria comprueba que las pantallas den lo mismo).

### D-017 — Google Play Billing 8 fijo
- Google Play **rechaza** versiones nuevas compiladas con Billing 7 desde el 31/08/2026 (con prórroga pedida, hasta el 1/11/2026). El `pubspec.lock` del repo había quedado en `in_app_purchase_android 0.4.0+8` = Billing **7.1.1**; la 1.1.8 publicada ya usaba Billing **8.0.0** (lo dice su crash).
- Ahora: `in_app_purchase: ^3.3.1` e `in_app_purchase_android: ^0.5.0` como dependencia **directa** (antes venía de rebote). Así no puede volver a bajar a Billing 7 y además la app usa sus tipos (`GooglePlayPurchaseDetails`) para no activar Pro con compras sin pagar (D-018). Comprobado: el APK lleva `billingclient.version = 8.0.0`.
- Si se sube a una versión mayor del paquete, revisar su CHANGELOG (la 0.5.0 sacó `queryPurchaseHistory`, que la app no usa).

### D-018 — Cómo se activa Pro
- Pro se activa **solo** en `PurchaseService._deliverProduct`, con una compra de `simple_pro_lifetime` **pagada**. Un test (`test/pro_purchase_test.dart`) falla si otro archivo de `lib/` pone Pro en `true`. Se borraron `ProService.activatePro/deactivatePro` y `PremiumService.setPremium`, que no usaba nadie.
- Google Play devuelve al restaurar **todas** las compras de la cuenta con estado "restaurada", también las que esperan pago (efectivo, transferencia). `PurchaseService.isPaid` mira el estado real (`PurchaseStateWrapper.purchased`); si no está pagada queda "pendiente", no se activa Pro y no se confirma (`completePurchase`).
- `PurchaseService` habla con la tienda a través de `PurchaseStore`: en la app es Google Play; en los tests, una tienda falsa (`resetForTesting`, marcado `@visibleForTesting`).
- `restorePurchases()` espera la respuesta de Google Play (máximo `restoreTimeout` = 8 s) y devuelve si Pro quedó activo. Configuración usa ese resultado (antes esperaba 1,2 s a ciegas y leía el texto del mensaje).

### D-019 — Pantallas Pro cerradas en el router y Bóveda tapada
- `AppRouter.proRoutes` (`/stats`, `/goals`, `/prediction`, `/monthly_analysis`) y `/add` con `isVault` abren la pantalla Pro si no hay Pro, venga de donde venga la navegación (antes solo lo controlaba `ActionController`).
- `VaultLockGate` (`lib/features/vault/widgets/vault_lock_gate.dart`) envuelve la Bóveda y sus pagos fijos: sin Pro, o con PIN de Bóveda y la Bóveda cerrada, muestra un candado en vez de los movimientos. Arregla que, al volver de segundo plano, la app cerraba la Bóveda pero la pantalla seguía mostrando lo secreto.
- Los Tips de salida en Deudas (Avalancha / Bola de nieve) piden Pro al tocarlos (P-05). Antes eran gratis aunque la Especificación dice que son Pro.
- Lo que promete Pro está en un solo lugar: `PremiumFlowService.proBenefitKeys` (textos `pro_benefit_*`). La pantalla Pro muestra los mismos cuatro.

### D-020 — Restaurar un respaldo nunca duplica
- Además de lo que ya hacía `BackupMerge` (id libre → se inserta; mismo id y misma entidad → se reemplaza; mismo id y otra cosa → fila nueva), `restoreBackupData` **saltea** una fila si la misma entidad ya está en el teléfono con **otro** id. Antes, restaurar dos veces en un teléfono con datos propios duplicaba lo que la primera vez había entrado como fila nueva.
- Cada fila que ya estaba en el teléfono "absorbe" una sola fila del archivo: si el archivo trae dos movimientos iguales (mismo monto, categoría, tipo y fecha), llegan los dos.
- "Misma entidad" compara el tipo normalizado (`Gasto` = `gasto`, `Transaction.normalizeType`) y las fechas como fechas (`2026-09-01` = `2026-09-01T00:00:00.000`). Antes un tipo viejo escrito distinto se duplicaba al restaurar en el mismo teléfono.
- `BackupController.buildBackupJson` / `restoreBackupJson` arman y leen el contenido; `exportBackup` / `restoreBackup` solo escriben y leen el archivo. Tests: `test/backup_roundtrip_test.dart` (ida y vuelta con y sin Bóveda, dos veces, teléfono con datos propios, archivo roto, formato v1).

### D-021 — Actualizar desde la 1.1.8 está probado (P-01)
- `test/db_upgrade_test.dart` arma una base con el esquema exacto de las versiones **12, 13, 14, 15 y 16** (la 12 sale de git, commit `e1464ef`), con datos, y la abre con la app de hoy: no se pierde nada, los montos quedan a centavos y después se pueden usar cuotas y pagos fijos de la Bóveda. También prueba que las migraciones corren **dos veces** sin cambiar nada y que una base **17** (más nueva) se abre sin borrar nada.
- Al abrir la base (`onOpen`, en cada arranque) se arregla `is_secret` vacío (`NULL` → `0`) en movimientos y pagos fijos: con `NULL` no aparecían ni en la lista normal ni en la Bóveda. Es barato y se puede repetir. **No** cambia la versión de la base (sigue en 16).
- Toda la migración corre dentro de una transacción de sqflite; un `ALTER TABLE` que falla (columna que ya existe) se saltea sin deshacer el resto (`_tryExecute`).

### D-022 — La huella necesita un PIN
> **Reemplazada en parte por D-035:** la huella ya no necesita PIN. Sigue valiendo lo del bloqueo tras PIN fallidos.

- `SecurityService.setBiometricActive(true)` no hace nada (devuelve `false`) si no hay PIN activo. En Configuración, prender la huella sin PIN primero pide crearlo. Apagar el PIN apaga también la huella.
- Motivo: sin PIN, si la huella deja de andar (sensor roto, huellas borradas) el usuario quedaba afuera de la app para siempre.
- Bloqueo tras PIN fallidos: 5 intentos libres, después 30 s, 60 s, 120 s… hasta 15 min; se guarda en el almacenamiento seguro (cerrar la app no lo saca) y lo comparten el PIN de la app y el de la Bóveda. `SecurityService.clock` (`@visibleForTesting`) permite probarlo sin esperar. El aviso muestra los segundos redondeados hacia arriba. Tests: `test/privacy_security_test.dart`.

### D-023 — Consentimiento de Crashlytics
- Crashlytics arranca apagado (`firebase_crashlytics_collection_enabled = false` en el AndroidManifest) y solo se prende si el usuario acepta en la pantalla de consentimiento.
- La respuesta se puede cambiar cuando se quiera en **Configuración → Legal → Enviar reportes de fallos** (`AppState.crashReportsEnabled`).
- Al apagarlo (o mientras no haya permiso) se borran los reportes guardados sin enviar (`deleteUnsentReports`): si no, Crashlytics los mandaría todos juntos al aceptar.
- `AppState.crashlyticsSwitch` (`@visibleForTesting`) se cambia en los tests por uno falso.

### D-024 — Una sola política de privacidad
- La pantalla de la app (`PrivacyPolicyScreen`) usa los textos `privacy_s1…s8_title/body` de `AppTranslations` (antes estaban escritos en el código, solo con `isSpanish`). Son **las mismas palabras** que `privacy.html` de la landing.
- Un test (`test/privacy_security_test.dart`) falla si las tres copias de la landing (`docs/`, `github_pages_root/`, `SimpleLanding/`) no son iguales o si la app y la web dicen cosas distintas.
- Al cambiar la política: cambiar las secciones en `AppTranslations` y en `docs/privacy.html` a la vez, y copiar el HTML a las otras dos carpetas.

### D-025 — Versión 1.1.9 (15) y test que la vigila
- `pubspec.yaml` dice `version: 1.1.9+15` y `android/app/build.gradle` dice `versionCode 15` / `versionName "1.1.9"`.
- `test/version_test.dart` falla si los dos archivos no dicen lo mismo o si el `versionCode` no es mayor que 14 (la 1.1.8 publicada). Al publicar una versión nueva, subir el número en los dos archivos y, si hace falta, el `_lastPublishedCode` del test.
- Tag `v1.1.9+15` en el commit `28fb0ed` (el que se compiló, D-012). AAB firmado con la llave de publicación (`CN=Simple App`), lleva Billing **8.0.0** (`billing.properties`), sha256 `b62e30a1…ef18eaa4`.

### D-026 — Cómo se unió `feature/mejoras-sesion` a `main` (P-07)
- `main` local tenía 2 commits de marzo 2026 ("dashboard ui update", `4041e57` y `07d5650`) que **nunca se subieron** a GitHub. Eran una versión vieja de lo que la rama de trabajo rehízo mejor (Crashlytics sin consentimiento, `group.example` en el widget) y traían 739 archivos de `android/app/build` y logs commiteados por error.
- No se mezclaron. Quedaron guardados en la rama **`archivo/main-marzo-2026`**, solo en esta compu (GitHub rechazó subirla, probablemente por los archivos de compilación pesados). No borrarla.
- `main` pasó a apuntar al mismo commit que `feature/mejoras-sesion` (en GitHub fue un avance directo, sin forzar: `origin/main` era el punto donde nació la rama).
- De acá en más: se trabaja en `feature/mejoras-sesion` y al publicar se adelanta `main` a ese commit.

### D-027 — Pro se revisa al volver a la app y se puede quitar (tarea extra, 1.1.10)
Tarea fuera de la tabla de chats, pedida por Miguel el 2026-10-05 a partir de lo aprendido en Cotiza. **PRO sigue siendo un pago único** (`simple_pro_lifetime`, producto único en Play Console, confirmado por Miguel): no hay suscripción que cancelar.
- **Cuándo se revisa la compra:** al arrancar (como antes), al volver a la app (`didChangeAppLifecycleState` → `resumed`, en `main.dart`; es el mismo aviso que daría `AppLifecycleListener.onResume`), al abrir la pantalla Pro y al abrir Configuración. Al volver a la app y en Configuración se revisa **solo si está guardado PRO** (`refreshOwnershipIfPro`), para no cruzarse con la compra en curso de alguien en Gratis.
- **Nunca dos a la vez:** `PurchaseService.refreshOwnership` devuelve la revisión que ya está corriendo.
- **Cuándo se quita PRO** (responde P-13): solo si Google Play **contesta bien** y entre las compras no hay una de PRO **pagada** (por ejemplo, se devolvió el dinero). Si Google Play da error, no hay internet o no contesta en 8 s, queda lo guardado: nunca se le saca PRO a alguien por falta de señal. Vale igual para "Restaurar compra".
- **Botón "Ver mi compra en Google Play"** (`ManagePurchaseButton`), solo con PRO, en Configuración y en la pantalla Pro. Abre `https://play.google.com/store/account/orderhistory` afuera de la app (`url_launcher`, `LaunchMode.externalApplication`). Si no se abre, avisa: "Entrá a Play Store > Pagos y suscripciones > Presupuesto e historial". Abajo: "Es un pago único: no hay suscripción que cancelar…". No se usa el enlace de suscripciones (`account/subscriptions?sku=…`) porque mostraría "no tenés suscripciones".
- Tildes corregidas en los mensajes de compra y en "Tus funciones PRO están habilitadas".
- Tests: `test/pro_purchase_test.dart` (grupo D-027: reembolso → Gratis, sigue pagada → PRO, error o sin respuesta → PRO, arranque, Gratis no pregunta, una sola revisión) y `test/pro_vault_test.dart` (abrir la pantalla Pro después del reembolso → Gratis; pagada → PRO y botón).
- Versión **1.1.10 (16)**, tag `v1.1.10+16`. No se actualizó ningún paquete (Billing ya estaba en 8.0.0, D-017).
- **Prueba en el teléfono:** comprar con una cuenta de prueba de licencias; en Play Console → Gestión de pedidos, reembolsar ese pedido con "quitar derecho de acceso"; esperar unos minutos y volver a la app **sin** limpiar la caché: tiene que pasar a Gratis. (Lo de "el mes dura 5 minutos" es solo para suscripciones.)

### D-028 — Chat 07: retoques visuales (y un solo mapa de íconos de categoría)
- Se agrega la fila **07** a la tabla de `CLAUDE.md`, pedida por Miguel el 2026-10-05. Es una tarea **solo visual**: no cambia funciones ni cálculos. Todo lo visual sigue la skill `diseno-simple`.
- **Íconos de categoría (responde P-10):** un solo archivo, `lib/core/ui/category_icons.dart` (`CategoryIcons.of`). Lo usan "Agregar movimiento" y la lista de movimientos (`transaction_tile.dart`); se borraron los dos mapas que tenía cada pantalla.
- `CategoryIcons.of` reconoce el nombre guardado en cualquier forma: español en singular o plural, con o sin tilde, mayúsculas, inglés o clave `cat_*` (`Regalo` = `Regalos` = `cat_gift`). Una categoría desconocida usa `Icons.category_rounded` (antes la lista usaba `receipt_long`, el mismo de Servicios, y se confundían).
- No toca la base ni los nombres guardados.
- Test: `test/category_icons_test.dart` (todas las categorías de "Agregar" tienen ícono propio, mismas variantes = mismo ícono, y falla si una pantalla vuelve a armar su propio mapa).

### D-029 — Reglas de diseño nuevas y auditoría (chat 07)
Miguel pidió auditar todo el diseño (`docs/AUDITORIA-DISENO.md`, puntos A-01…A-14) y eligió el 2026-10-05:
- **Letra:** los tamaños que más se usaban pasan a ser estilos con nombre en `AppTextStyles`: `labelSmall` (11, etiqueta chica en MAYÚSCULAS), `amountList` (15, monto dentro de una lista) y `titleSmall` (18, título de tarjeta chica o panel). No se fuerza todo a los tamaños viejos.
- **Mayúsculas:** los botones principales van siempre en MAYÚSCULAS (`GradientButton` lo hace solo). Las etiquetas de sección (`subLabel`, `labelSmall`) también.
- **Botón principal:** `GradientButton`, radio `lg` (24) por defecto. `AppButton` queda como atajo que usa `GradientButton` por dentro: violeta = gradiente de marca, dorado = dorado liso con texto `darkBackground`.
- **Pills:** existe `AppPill` (`lib/core/ui/widgets/app_pill.dart`) con las medidas de la skill (alto 32, zona táctil 48, variantes con ícono, ancho completo y toque largo). Las chips de fecha y tarjeta de "Agregar movimiento" y la pill del mes usan `AppPill`.
- **Tarjetas lado a lado** (Ingresos / Gastos): mismo alto y mismo tamaño de monto, el que hace entrar al más largo. El borde no cambia de grosor al seleccionar.
- **Segmentado** (Día / Mes): opciones 20×10, radio `sm`, letra 13/w800, fondo violeta lleno al elegir; el peso de la letra no cambia.
- **Ajustes:** cada sección va en una `GlassCard`, como el resto de la app.
- **Colores:** nuevos tokens `AppColors.amber`, `sky`, `violet` (los nombraba la skill y no existían) y `AppColors.overlay` (fondo del "cargando"). El naranja ya no es acento (menú rápido) y los gráficos no usan verde/rojo. Un test falla si una pantalla escribe `Color(0x…)` o un color de Material.
- **Alcance:** se arregló lo que se ve (A-01 a A-09 y A-13). Los espacios y radios sueltos del código (A-10, A-11) se pasan a tokens solo en los archivos que se tocan.
- Tests: `test/design_cards_test.dart`.

### D-030 — Cada cosa se ve igual en todas las pantallas
Regla de Miguel (2026-10-05, con capturas): **un mismo elemento se ve siempre igual**, cambie la pantalla, el período (Día / Mes) o el monto.
- Primer caso: las tarjetas de Ingresos / Gastos. El monto usa un tamaño **fijo**, `AppTextStyles.amountCard` (13, w900), con $ 918 o con $ 609.099.096.909,60. Antes era 20 y solo se achicaba con montos largos, así que la tarjeta cambiaba de una pantalla a otra. Solo si un monto no entra, los dos se achican juntos (D-029).
- Segundo caso (mismo día): la **tarjeta de balance** del inicio. El monto usa `AppTextStyles.balanceCardAmount` (32, fijo; antes 42 y se achicaba solo con montos largos) y la flecha 22.
- El renglón del monto tiene **alto fijo** (`amountLineHeight`, `lib/core/ui/amount_line.dart`): aunque un monto gigante tenga que achicarse, la tarjeta no cambia de alto. Probado en el emulador: Día y Mes miden igual.
- Para cualquier componente: nada de tamaños que dependan del contenido o de la pantalla. Si un texto no entra, se achica igual en todas las copias del componente que se ven juntas.
- Tests: `test/design_cards_test.dart` (balance e Ingresos/Gastos miden lo mismo con $ 1.530 y con $ 609.099.095.991,60).

### D-031 — Sin flechas de subida o bajada
Pedido de Miguel (2026-10-05): las flechas ↑ / ↓ al lado de un monto **no van en ninguna parte**.
- Se sacó la flecha del monto de la tarjeta de balance. Un saldo negativo se ve igual por su "-" (`CurrencyService.format` lo pone siempre).
- En el menú rápido, "Agregar ingreso" y "Agregar gasto" (también en la Bóveda) usan `+` y `−`, como los botones de abajo, en vez de flechas.
- Quedan los íconos de tendencia de Análisis mensual, que está oculto (D-013); si se vuelve a mostrar, se cambian.
- Test: `test/design_cards_test.dart` falla si una pantalla visible usa `Icons.arrow_upward` / `arrow_downward`.

### D-032 — Sistema de diseño modular (aprobado, se hace en el chat 08)
Miguel aprobó el 2026-10-05 la propuesta `docs/SISTEMA-DISENO.md`:
- **Las 8 reglas tal cual (R-1 a R-8).** La central: cada cosa que se ve se dibuja en **un solo módulo** de `lib/core/ui/`; un cambio de diseño se hace en el módulo y cambia en todas las pantallas. Si una pantalla necesita algo distinto, se agrega una variante con nombre al módulo, nunca una copia.
- **La tabla de íconos tal cual:** un concepto, un ícono, todos `…_rounded`, desde un catálogo `AppIcons`. Cambian a la vista: Metas → alcancía (`savings_rounded`), PIN → `pin_rounded`, Tips de salida → lamparita, Avalancha → `landslide_rounded`, Pagar → `paid_rounded`, Respaldo → `backup_rounded`.
- **Margen de pantalla 24 en todas** (`AppSpacing.screen`, a crear en el chat 08). Reemplaza el "md (16)" de la skill. Deudas ya volvió a 24 en el chat 07; Ajustes queda para el 08.
- Se hace en un **chat nuevo, 08**, con el plan de 8 pasos del documento. Cada paso deja analyze y test en verde y se sube aparte.

### D-033 — Chat 08: sistema de diseño modular aplicado
Se hizo el plan de 8 pasos de `docs/SISTEMA-DISENO.md` (D-032). Todo lo que se ve distinto lo aprobó Miguel antes, con dibujos "hoy / propuesta".
- **Íconos:** catálogo `AppIcons` (un concepto, un ícono, todos `…_rounded`) y escala `AppIconSize`. Además de la tabla de D-032, Miguel eligió: "Ver movimientos" (Estadísticas) usa el ícono de Movimientos y "Ver mi compra" el de Pro (antes usaban el de la categoría Servicios); los íconos sueltos pasaron a `…_rounded`. La deuda ya no cambia de ícono por su nombre.
- **Margen de pantalla:** `AppSpacing.screen` = 24 (Ajustes pasó de 16 a 24).
- **Módulos nuevos** (`lib/core/ui/widgets/`): `AppLogo`, `AppRoundButton` (el botón de menú quedó igual a los `+`), `AppActionButton`, `AppIconBox`, `AppSectionTitle` (todos grises; Ajustes dejó el violeta), `AppEmptyState`, `AppProgressBar` (alto 8, color liso; Metas dejó el degradado), `AppSheet` (+ `AppSheetTitle`, `AppSheetOption`), `AppSegmented` (Ingreso/Gasto en MAYÚSCULAS), `AppSecondaryButton`, `AppListRow` (+ `.setting` para Ajustes, caja violeta), `AppAmount.list`, `ProBenefitList` (ícono propio en caja violeta, en la pantalla Pro y en el aviso).
- **Tema (R-6):** diálogos, botones de texto (como están escritos, violetas; rojo solo para borrar), interruptores, checkbox, divisor e indicador de carga se configuran en `AppTheme.brandTheme`.
- **Campos:** los de Deudas y Metas usan `GlassInput`. **Filtros** de Movimientos: `AppPill`. **Política:** `GradientButton`.
- **Letras con nombre** para los tamaños que estaban escritos a mano (`screenTitle`, `headline`, `amountHighlight`, `amountHero`, `amountInput`, `price`, `pinDigit`, `badge`, `emoji`, `rowTitle`, `rowSubtitle`, `segmentLabel`, `secondaryButtonLabel`). Token nuevo `AppColors.softTextDim`; radios `AppRadius.round` (18) y `bar` (4).
- **Borrado:** `AppCard`, `NeonShadow`, `AppShadows`, `AppTheme.lightTheme`, `glassDecoration` y el alias `neonTheme`.
- **Catálogo visual:** `lib/features/dev/design_catalog_screen.dart`, se abre desde Ajustes → DEV (solo modo desarrollo; no está en el router).
- **Skill:** la versión nueva de `diseno-simple` está en `.claude/skills/diseno-simple/SKILL.md` (P-20).
- **Tests (R-7):** `test/design_cards_test.dart` y `test/design_modules_test.dart`. Fallan si una pantalla (`lib/features/`, `lib/core/flow/`) escribe `Icons.`, `fontSize:` con número, `TextStyle(`, un radio con número, `showModalBottomSheet`, `LinearProgressIndicator`, `ElevatedButton`/`OutlinedButton`, o si crece la lista de `BoxDecoration` hechas a mano (solo puede achicarse). También miden que cada módulo tenga siempre el mismo tamaño.
- No cambió ninguna función ni cálculo.

### D-034 — Chat 09: limpieza
Se agrega la fila **09** a la tabla de `CLAUDE.md`, pedida por Miguel el 2026-10-05. No cambia funciones ni cálculos; lo que se vea distinto se le consulta antes.
- Borrar textos y código sin uso: P-09, P-12, P-15 y P-19.
- Mensajes de compra (`PurchaseService`) pasan a `AppTranslations`, en español e inglés (P-14).
- **La app habla de "tú"** en español (respuesta de Miguel a P-21): "Puedes gastar hoy", "Agrega", "Elige", "Inténtalo"… Todo texto nuevo en español va en "tú".
- Aviso flotante que queda fuera de la pantalla (P-22): `AppScaffold` ya no pone la zona de botones vacía cuando la pantalla no tiene menú ni botón.

### D-035 — Huella y PIN se eligen por separado (chat 10, responde P-16)
Pedido por Miguel el 2026-10-06. **Reemplaza la primera parte de D-022** ("la huella necesita un PIN"); el bloqueo tras 5 PIN fallidos sigue igual.
- En Configuración, **PIN** y **Huella** son dos interruptores independientes. Cada usuario elige: solo PIN, solo huella o los dos. Prender la huella ya no pide crear un PIN, y apagar el PIN ya no apaga la huella.
- **Solo huella:** al abrir la app no se muestra el teclado de números (no serviría). Se muestra "Usar huella", que también acepta el bloqueo del teléfono (`biometricOnly: false`): ese es el repuesto si la huella falla.
- **Si el teléfono ya no tiene ningún bloqueo** (solo huella y `isDeviceSupported` da falso): la app deja entrar, apaga la huella y avisa. Es seguro porque sacar el bloqueo del teléfono exige conocerlo. Si la consulta da error, **no** se deja entrar. Lo hace `SecurityService.releaseIfPhoneHasNoLock`; `SecurityService.deviceHasLock` (`@visibleForTesting`) se cambia en los tests.
- Usuarios viejos con solo huella (P-16) no tienen que hacer nada: quedan como "solo huella".
- La política (§6, app y las tres copias de `privacy.html`) dice lo mismo (D-024).
- Tests: `test/privacy_security_test.dart`, grupo `huella (D-035)`.
- Versión **1.1.11 (17)**, tag `v1.1.11+17` en el commit `5280be5` (el que se compiló, D-012). AAB firmado con la llave de publicación (`CN=Simple App`), sha256 `4aed1f01…c373668b`. **En producción desde el 2026-10-06.**

### D-036 — Chat 11: versión 1.1.12 (18) con P-23, P-24 y P-25
Pedido por Miguel el 2026-10-13. Se agrega la fila **11** a la tabla de `CLAUDE.md`.
- **P-25:** el interruptor del recordatorio no se movía en la versión de la tienda (R8 rompía Gson dentro de `flutter_local_notifications`). Arreglado en `a0f499d`.
- **P-23:** el botón de menú tapa GUARDAR en pantallas 18:9. Se le muestran a Miguel las dos opciones antes de tocar nada.
- **P-24:** el ícono nuevo pasa a la app (`mipmap-*`, ícono adaptable `mipmap-anydpi-v26`, web).
- **Llave de subida nueva:** `E:\06 Mis apps\keys\simple\simple-upload-keystore.jks`, alias `simple_upload`, SHA-1 `14:14:F0:8F…20:7F`. **Vale desde el 2026-10-15 00:29 (hora de Argentina)**: antes de eso Play rechaza un AAB firmado con ella. `android/key.properties` (no va a git) apunta a esa ruta.
- Al final: versión **1.1.12 (18)**, tag (D-012), AAB firmado con la llave nueva y subido después del 15/10 00:29.
- Hecho el 2026-10-13: tag `v1.1.12+18` en el commit `5ae9901` (el que se compiló). AAB firmado con la llave de subida nueva (`CN=Simple App`, SHA-1 `14:14:F0:8F…20:7F`), sha256 `fb3818f3…04690997af`. En `mapping.txt` quedan sin renombrar `TypeToken` y `NotificationDetails` (P-25). **Falta subirlo** a Play después del 15/10 00:29.

### D-037 — Billing 9.1.0 y Flutter 3.47.9 (2026-11-06)
- Play bloqueaba actualizaciones (alerta "usar Billing 8.0.0 o posterior", plazo 31/10/2026) por paquetes viejos activos en alpha (1.1.4) e interna (1.1.6). La 1.1.12 ya traía Billing 8.0.0; se subió a **9.1.0** (recomendado por Play) con `in_app_purchase_android` 0.5.5 (lock y `pubspec.yaml` con `^0.5.5`).
- 0.5.5 exige Dart 3.12+: Flutter pasó de 3.41.9 a **3.47.9** (Dart 3.13.7), instalado aparte en `C:\flutter-3.47.9` (el PATH de usuario apunta ahí; `C:\flutter` queda de respaldo).
- Android: Gradle 8.11.1 → **8.14**, AGP 8.9.1 → **8.11.1**, Kotlin 2.1.0 → **2.2.20** (mínimos del Flutter nuevo). Flutter sumó `android.builtInKotlin=false` y `android.newDsl=false` a `gradle.properties`. Aviso: Flutter pedirá Kotlin 2.3.20+ más adelante.
- 0.5.5: `billingUnavailable` reemplaza a `error` cuando el sistema bloquea Play Store; `PurchaseService` no compara códigos, no hizo falta cambiar código.
- Comprobado: 242 tests pasan, `flutter analyze` sin errores (33 avisos `unused_catch_stack`), AAB 1.1.12 (18) con `billing_client=9.1.0`, sha256 `4CB396EF…74CB`. **Falta:** probar compra/restaurar/reembolso en teléfono, subir a producción + interna + alpha, y revisar "Ver paquetes de aplicaciones" en Play Console. Si Play dice que el código 18 ya existe, pasar a 1.1.13 (19).
- Otras apps (Bruma, MixFlow, Cotiza) no se probaron con el Flutter nuevo.
- Hecho el 2026-11-06: versión **1.1.13 (19)**, tag `v1.1.13+19` en el commit `dbbd967` (el que se compiló; Billing en `d9a0fcb`). AAB firmado con la llave de subida nueva (SHA-1 `14:14:F0:8F…20:7F`), 62,6 MB, sha256 `84e3fce7…68be94`, en `buildpp\outputsundleeleasepp-release.aab`. **Falta:** pruebas en teléfono y subida a Play.

### D-038 — Auditoría general (2026-11-11)
Tarea fuera de la tabla de chats, pedida por Miguel ("audita y repara todo lo que haga falta"). Se revisó todo `lib/`, Android y los tests. Arreglado:
- **El botón "atrás" de Android saltaba el bloqueo de la app.** Al volver de segundo plano se abre la pantalla de PIN encima de la que estaba; con "atrás" se cerraba y quedaba todo a la vista sin PIN ni huella. Ahora, con la app bloqueada, `PinScreen` no se puede cerrar con "atrás" (`PopScope`): "atrás" sale de la app. Con la app abierta (Ajustes pide el PIN actual antes de apagarlo) "atrás" sigue cancelando. Tests: `test/privacy_security_test.dart`.
- **La tecla "." no escribía decimales.** En teclados que solo traen "." (teléfono en inglés, Samsung) no se podían cargar centavos. `CurrencyInputFormatter` toma un "." recién tipeado como coma; pegar "600.000" se sigue leyendo como miles. Test: `test/currency_service_test.dart`.
- **Metas:** borrar una meta pide confirmación, igual que Deudas (antes un toque la borraba con lo ahorrado; textos `delete_goal_title` / `delete_goal_body`). Editar una meta con la fecha vencida ya no rompe el calendario. El total ahorrado y las metas activas se cuentan en centavos (D-005).
- **Deudas:** no se guarda una deuda sin nombre (solo espacios) o con total cero.
- **Arranque:** si Firebase no inicia, la app abre igual (antes quedaba en blanco).
- **`flutter analyze` limpio otra vez** (D-010): se sacaron los 33 avisos `unused_catch_stack` de `database_helper.dart` que había dejado el Flutter nuevo (D-037).
- Comprobado: `flutter analyze` sin problemas, **245 tests** pasan. No cambió la base de datos, ni la versión, ni ningún cálculo de las pantallas. **Falta:** probar en el teléfono y publicar (sería 1.1.14 (20)).
- Quedó para decidir: P-26 (huella y Bóveda) y P-27 (detalles menores).

### D-039 — Reto 365 de ahorro (2026-12-22)
Pedido y aprobado por Miguel. Rama `feature/reto-365`. Código en `lib/features/challenge/`.
- **Gratis**, con ítem "Reto" en el menú entre Pagos fijos y Ajustes.
- **Cuentas** en `SavingsChallenge` (sin base ni pantalla): 365 cuadritos, el n vale n × escala. Orden por parejas, primero el grande: 365, 1, 364, 2 … **184, 182, 183**. Ritmo = tachados − días transcurridos (el primer día, antes de guardar, da 1 atrasado).
- **Tipo de movimiento nuevo, `ahorro`** (`Transaction.typeSavings`). Reemplaza lo de D-016 "un tipo que no es ingreso cuenta como gasto": baja el saldo (`calculateBalance`) y "Puedes gastar hoy" (salvo con presupuesto mensual), pero no suma en gastos ni en Estadísticas. Se ve violeta. No se edita con el formulario ni va a la Bóveda; se borra como cualquier movimiento, y borrarlo no destacha el cuadrito.
- **Solo "Ya lo guardé" anota el ahorro**, si "Registrar ahorro" está prendido. La grilla solo tacha. Destachar borra también el ahorro. Cambiar la escala no cambia los ahorros ya anotados.
- **Base 17:** tablas `challenge` (una fila) y `challenge_marks`, y columna `transactions.challenge_square`. El vínculo va por número de cuadrito, no por id, porque al restaurar los ids cambian.
- **Respaldo:** clave `challenge` en el mismo archivo. Restaurar suma tachados; no pisa fechas, ni los ajustes si ya hay algo tachado. Una app anterior a esta versión ignora el reto y lee los ahorros como gastos.
- **Recordatorio propio**, apagado de entrada (21:00). La librería ignora la fecha de un aviso diario, así que son siete semanales y se saltea el de hoy si ya se guardó.
- **Deshacer:** un solo paso, mientras la app siga abierta.
- **Diseño:** la barra usa `progressGradient` por pedido de Miguel (excepción a D-033), como `AppProgressBar.gradient`. Módulo nuevo `AppChallengeSquare`.
- Tests: `savings_challenge_test`, `challenge_flow_test`, `challenge_screen_test` y `db_upgrade_test`.
- Hecho el 2026-12-22: versión **1.1.14 (20)**, tag `v1.1.14+20` en el commit `5166185` (el que se compiló; trae también D-038 y D-040). `flutter analyze` limpio y 281 tests pasan. AAB firmado con la llave de subida nueva (SHA-1 `14:14:F0:8F…20:7F`), sha256 `466124f4…298782`, en `build/app/outputs/bundle/release/app-release.aab`.
- Enviada a **producción** el 2026-12-22 (lanzamiento completo, 100 %), por pedido de Miguel. Falta que Google la apruebe y probarla en el teléfono. En prueba interna (en pausa) quedó un borrador con el mismo paquete, sin publicar.

### D-040 — Los 5 fallos de Crashlytics (2026-12-22)
Revisados con los mails de aviso (resumen recortado) y el código.
| Issue | Versiones | Qué es | Estado |
|---|---|---|---|
| `144afef5` Floating SnackBar | 1.1.4, 1.1.10 | El aviso quedaba arriba del borde. P-22 lo arregló solo en pantallas sin botones; seguía en las que tienen + (Inicio, Deudas, Metas, Bóveda) | Arreglado ahora |
| `faab73ef` compras | 1.1.8 | `ProxyBillingActivity`, de Google (P-03). Mirado el código de Billing 9.1.0: sigue sin controlar que falte la pantalla de pago | No se puede arreglar desde la app |
| `152079d5` TypeToken | 1.1.5 | R8 rompía Gson en los recordatorios (P-25) | Arreglado en la 1.1.12 (`a0f499d`) |
| `babbf348` Glance | 1.1.0 | Widget viejo de pantalla de inicio (`home_widget`), sacado en `3956ce8` | Ya no existe ese código |
- **Avisos:** en `AppScaffold`, el `Align` del botón lleva `heightFactor: 1`; sin eso ocupaba toda la pantalla. Test: `test/snackbar_test.dart`, con las cinco combinaciones de botones.
- **"Movimiento borrado · Deshacer"** lleva `persist: false`: en este Flutter un aviso con botón queda fijo si no se dice, y no respetaba sus 5 segundos.
- **Crashlytics apagado en modo desarrollo** (`AppState._setCrashlytics`). El error "Floating SnackBar" Flutter solo lo lanza en desarrollo: esas 84 fallas no vinieron de la versión de la tienda. En la tienda el aviso simplemente no se veía.
