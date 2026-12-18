# Своя сборка Godot (Mariner)

Движок — **форк [shibisty/godot](https://github.com/shibisty/godot)**, отдельный репозиторий (на ПК — `Documents\godot`, рядом с игрой `Documents\ship-simulator`).
Godot **4.8-stable** (до 17.12.2026 — 4.7.2-stable) + наши изменения (E1–E25, F1–F6, M1–M8, G1–G7, G4b, G4c, G5d, G6b, G7b, G7c, E13b, E14c, G5e, E10c, E5d, E7b, E24c, AA1–AA4, GB1–GB3, L1–L2, V1–V5, исправления, тесты). Что в форке отличается от ванилы — его `README.md`.
Эта папка — `mariner/` в корне форка: сборка, e2e-сцены, серия патчей, журнал прогонов. В репозитории игры движка больше нет —
игра берёт готовый редактор из `mariner\bin` (`..\godot\mariner\bin\godot.windows.editor.x86_64.exe` от корня игры).
Обновить движок — `git pull` в форке и `mariner\build_windows.bat`.

`patches/` — та же серия, выгруженная из форка по одному патчу на задачу (`git am` поверх **4.8-stable**): для
ревью и для `test_patches.sh`. Источник правды — форк.

**С 17.12.2026 форк — на Godot 4.8-stable** (план U1–U6, проект Godot, `claude/engine_upgrade_48.md`). Серия
перевыпущена от `4.8-stable` (119 патчей); старая, от 4.7.2, — в `patches-4.7.2/`, дерево 4.7.2 — ветка `4.7.2`.
**Номера в этом файле ниже — серии 4.7.2.** Соответствие: `0001`–`0016` те же; `0017` (E11) и `0030` (E17) убраны
(решения D1, D2: у 4.8 свои контактные тени и стриминг текстур); `0018`–`0029` → на 1 меньше; `0031`–`0118` → на 2
меньше; новые `0117` DG-M (рассеивающие заменители для DDGI, был в форке, но не в серии), `0118` fixes (тесты AU,
режимы файлов, clang-format), `0119` «port to Godot 4.8» — всё, что потребовал переход сверх наложения серии (сдвиги
битов и констант, требования 4.8, D1–D3). M3 (multi-bounce AO) — тоже у 4.8 своё (D3), M1–M2 остались. Разделы E11,
E17, M3 ниже — история. План — `docs/engine_plan.md` (в корне репозитория).

* **Снимки** в таблице — кадры e2e-сцен (`mariner/tests/<папка>/<сцена>.gd`, она же — пример использования фичи):
  прогон `mariner\tests\run_e2e.ps1 -Shots` сохраняет каждый кадр, который сцена читает, в
  `tests/_runs/<прогон>/shots/`; выбранные (обычно «без фичи / с фичей») — в `mariner/docs/shots/`. «—» — у патча
  нет картинки (сборка, драйвер, исправление, API без изображения).
* **Журнал проверок на ПК** (что показали прогоны пользователя) — `mariner/docs/pc_checks.md`.

| патч | что | снимок · сцена-пример |
|---|---|---|
| `0001` E1 | `PREVIOUS_FRAME` в вершинном шейдере (true, когда вершинная функция считается для прошлого кадра — для векторов движения; на Mobile/Compatibility всегда false) и `render_mode motion_vectors_transparent` (прозрачный проход пишет векторы движения только у таких материалов). Вода FFT по ним даёт правильные векторы — TAA/FSR2/DLSS не смазывают волны и пену | — |
| `0002` E2 | **NVIDIA DLSS Super Resolution / DLAA** через NVIDIA Streamline — перенос DLSS-части форка NVIDIA (`NVIDIA-RTX/godot`, ветка `nvidia-pt-dlss`, без трассировки пути и Ray Reconstruction; генерация кадров и Reflex — патч E3). Новый режим `Viewport.SCALING_3D_MODE_DLSS` (= 6, дописан в конец), синглтон `Streamline`, настройки `rendering/streamline/*`. Forward+, D3D12 и Vulkan, только Windows | — |
| `0003` E2b | **NVIDIA Nsight Aftermath** (дампы падений GPU) и **PIX-метки** на D3D12 — из того же коммита форка NVIDIA. Опция SCons `use_aftermath` (по умолчанию `no`, `build_windows.bat` передаёт `yes`; без SDK сборка идёт без Aftermath). Флаги запуска `--debug-shaders` (= `--generate-spirv-debug-info`, включает Aftermath) и `--gpu-markers` (метки проходов для Nsight Graphics / PIX / RenderDoc) | — |
| `0004` E5a | **Основа трассировки лучей** — перенос инфраструктуры форка NVIDIA без трассировщика пути. В RD: ray query на Vulkan (`VK_KHR_ray_query` — в 4.7.2 RT-API RD уже есть, но ray query не включался), обновление (refit) BLAS (`blas_update`), массивы текстур переменной длины (bindless). В Forward+: TLAS сцены на вьюпорт (меши, MultiMesh, скиннинг/blend shapes) с данными геометрии и материалов — для своих CompositorEffect. Только Vulkan; на D3D12 — «нет поддержки» без падений (D3D12 — с патча E5d `0075`) | — |
| `0005` E4 | **Поздний непрозрачный проход** — `render_mode opaque_late`: материал остаётся непрозрачным, даже если читает `hint_screen_texture` / `hint_depth_texture`; Forward+ рисует такие поверхности сразу после непрозрачных, а чтение экрана/глубины в них — снимок сцены до них. Для воды с толщей: глубина, нормали, векторы движения, вода в кадре для стёкол. Снимок — эффектам компоновщика (`RenderSceneBuffersRD.get_opaque_late_color/depth`). Без таких материалов ничего не меняется; Mobile/Compatibility режим игнорируют | — |
| `0006` | **Тесты патчей** — doctest-тесты движка `tests/mariner/test_mariner_*.cpp` (E1–E5a: шейдерный язык/компилятор, перечисления, свойства и их значения по умолчанию, настройки проекта, привязки ClassDB, путь «DLSS/Streamline недоступен»). Попадают только в сборку с `tests=yes`, обычные сборки не меняются | — |
| `0007` E3 | **NVIDIA DLSS Frame Generation (в т. ч. Multi Frame Generation 3x/4x) + Reflex + PCL** — перенос ветки форка NVIDIA `worktree-dlss-fg-reflex` (60c9f97) вручную + свой HUD-less цвет (интерфейс не интерполируется). `Viewport.frame_generation`, `RenderingServer.viewport_set_frame_generation`, настройки `rendering/streamline/reflex_mode`, `reflex_frame_limit_us`, `frame_generation_frames`, новые методы синглтона `Streamline`. Только игра (не редактор), Forward+, D3D12 и Vulkan, Windows. Тесты — `tests/mariner/test_mariner_framegen.cpp` в том же патче | — |
| `0008` E6 | **Асинхронный compute — вторая (только compute) очередь GPU.** `RenderingDevice.async_compute_begin()` / `async_compute_end()`: compute-списки, `buffer_update/clear/copy`, `texture_copy/clear`, `buffer/texture_get_data_async` и метки между ними идут во второй граф и в отдельную очередь, параллельно основной. Синхронизация — timeline-семафоры (Vulkan 1.2, fence D3D12): работа кадра N ждёт основную очередь кадра N-1, основная кадра N+1 ждёт её. Флаги ресурсов `TEXTURE_USAGE_ASYNC_COMPUTE_BIT` / `BUFFER_CREATION_ASYNC_COMPUTE_BIT`, настройка `rendering/rendering_device/async_compute`, `async_compute_is_supported/is_active/set_enabled/get_info`. Всё, что нельзя безопасно, — само на основной очереди. D3D12 и Vulkan; тесты — `tests/mariner/test_mariner_async_compute.cpp` | — |
| `0009` E5c | **Трассировщик пути (фоторежим)** — перенос трассировщика форка NVIDIA (логика raygen/closest hit, BRDF, свет с NEE, туман) одним вычислительным шейдером с inline ray query на TLAS патча E5a. Свойства `Environment.pathtracing_*` (как в форке + накопление, предел сэмплов, срез «светлячков»), накопление по кадрам, пока камера/сцена/свет те же (`Viewport.get_pathtracing_sample_count()`, `reset_pathtracing()`), небо — растровым шейдером неба за промахами и картой освещения для остальных лучей, вода — диэлектрическая среда (`rt_ior` у ShaderMaterial; детали пикселя — карты наклонов `rt_wave_*` и рисунок пены `rt_foam_*`), объёмный туман растра поверх. Только Vulkan; DLSS Ray Reconstruction не перенесён. Тесты — `tests/mariner/test_mariner_pathtracing.cpp` | <img src="docs/shots/0009.png" height="72"><br>`e12/pt_smoke.gd` |
| `0010` E7 | **Mesh/task-шейдеры** в `RenderingDevice` (Vulkan, `VK_EXT_mesh_shader`): стадии `SHADER_STAGE_TASK` / `SHADER_STAGE_MESH` (секции `#[task]` / `#[mesh]` в `.glsl`, `RDShaderSource.source_task/source_mesh`), конвейер task + mesh + fragment без вершинного входа, `draw_list_draw_mesh_tasks()` / `_indirect()` / `_indirect_count()`, `SUPPORTS_MESH_SHADER`, `SUPPORTS_MESH_SHADER_INDIRECT_COUNT`, лимиты (выход вершин/примитивов, группы, payload). На D3D12 — с патча E7b `0076` (SPIRV-Cross → HLSL → DXC), Metal — заглушки. В игре — отладочный вид Shift+F4. Тесты — `tests/mariner/test_mariner_mesh_shaders.cpp` | `e7/mesh_shader.gd` |
| `0011` E8 | **Compute на второй видеокарте** (обычно встроенной рядом с дискретной; план MG): `RenderingServer.get_physical_devices()` — физические устройства драйвера (имя, производитель, тип, память, общая ли с ЦП, основное ли) и `RenderingServer.create_local_rendering_device_on(device_index)` — локальный `RenderingDevice` на выбранном устройстве (compute и копии; без графической очереди — только compute). Vulkan и D3D12 (Metal — одно устройство). Локальные устройства не проходят через Streamline/Aftermath/XR; на Vulkan с Streamline они идут мимо `sl.interposer.dll` прямо в загрузчик Vulkan. В игре — `ComputeDevices`, строка «Вторая видеокарта» в F9, Shift+F9 — проверочная задача. Тесты — `tests/mariner/test_mariner_second_gpu.cpp` | — |
| `0012` core | **Форк узнаётся в любой сборке**: тег `OS.has_feature("mariner")` всегда есть (редактор, шаблоны, любой `BUILD_NAME`), имя сборки по умолчанию — `mariner` (`BUILD_NAME` его только переопределяет). Сборке не нужны особые флаги, игра не зависит от имени сборки. Тест — `tests/mariner/test_mariner_core.cpp` | — |
| `0013` E6 fix | **Барьеры второй очереди**: при первом использовании ресурса в графе асинхронного compute маска стадий источника (TOP_OF_PIPE) не покрывала доступ прошлого использования (копия на основной очереди) — ошибка слоя проверки `VUID-vkCmdPipelineBarrier-pImageMemoryBarriers-02819` на FFT моря (прогон 30.10). Теперь к стадиям добавляются те, что нужны доступу (копия, очистка, compute, косвенный вызов; host/memory — все команды). Тест — в `test_mariner_async_compute.cpp` | — |
| `0014` E9 | **Исправления:** утечка и потеря буфера команд indirect MultiMesh; падение при выходе, если ответ асинхронного чтения RD — лямбда GDScript | `fixes_e2e/lambda_exit.gd`, `fixes_e2e/multimesh_leak.gd` |
| `0015` E10 | **Кэш теней солнца**: статика каскадов рисуется один раз, динамика — каждый кадр поверх (`GeometryInstance3D.shadow_cache_mode`) | <img src="docs/shots/0015.png" height="72"><br>`e10/shadow_cache.gd` |
| `0016` E10b | **Своя карта тени судна** вдоль солнца (`DirectionalLight3D.object_shadow_*`) | <img src="docs/shots/0016.png" height="72"><br>`e10/object_shadow.gd` |
| `0017` E11 | **Контактные тени** солнца по экрану (`DirectionalLight3D.contact_shadow_length`) | <img src="docs/shots/0017.png" height="72"><br>`e11/contact_shadows.gd` |
| `0018`–`0023` E12 | **DDGI** на трассировке лучей: мировая сетка у камеры, сдвиг зондов и бюджет, сетка судна `DDGIVolume3D`, заместители только для лучей (`raytracing_mode`), каналы «небо» и «лампы», плоскость моря. Vulkan + ray query | <img src="docs/shots/0018.png" height="72"><br>`e12/ddgi.gd`, `e12/channels.gd` |
| `0024` E13 | **Отсечение закрытого** по глубине прошлых кадров, без окклюдеров (`Viewport.use_hiz_occlusion_culling`) | <img src="docs/shots/0024.png" height="72"><br>`e13/hiz.gd` |
| `0025` E14a | Instance-параметры занимают столько ячеек, сколько используют (сток — 16 на экземпляр) | <img src="docs/shots/0025.png" height="72"><br>`e14/instance_uniforms.gd` |
| `0026` E14b | Отбор экземпляров indirect MultiMesh по проходам теней на GPU (`RS.multimesh_set_indirect_shadow_culling`) | <img src="docs/shots/0026.png" height="72"><br>`e14/shadow_cull.gd` |
| `0027` E15a | **Размытие движением** по векторам движения (`CameraAttributes.motion_blur_*`) | <img src="docs/shots/0027.png" height="72"><br>`e15/motion_blur.gd` |
| `0028` E15b | **Блики и грязь на объективе** (`CameraAttributes.lens_flare_*`, `lens_dirt_*`) | <img src="docs/shots/0028.png" height="72"><br>`e15/lens_flare.gd` |
| `0029` E16 | **Параллакс с самозатенением** и глубиной в BaseMaterial3D, `MAIN_LIGHT_DIRECTION` / `MAIN_LIGHT_SHADOW`; исправление стока: свой проход глубины у шейдера с `DEPTH` | <img src="docs/shots/0029.png" height="72"><br>`e16/parallax.gd` |
| `0030` E17 | **Стриминг мипов текстур** (`rendering/textures/streaming/*`) | <img src="docs/shots/0030.png" height="72"><br>`e17/streaming.gd` |
| `0031` E18 | **GTAO с bent normals** — код Spartan Engine (MIT `cb258a150`) (`Environment.ssao_gtao`) | <img src="docs/shots/0031.png" height="72"><br>`e18/gtao.gd` |
| `0032` E19 | **Динамическое разрешение** (`Viewport.dynamic_resolution_*`) | <img src="docs/shots/0032.png" height="72"><br>`e19/drs.gd` |
| `0033` E21 | **Цветные полупрозрачные тени** солнца (`GeometryInstance3D.shadow_translucent`) | <img src="docs/shots/0033.png" height="72"><br>`e21/translucent.gd` |
| `0034` E22 | **Столкновение GPU-частиц с экраном** (`GPUParticles3D.collision_screen_space`) | <img src="docs/shots/0034.png" height="72"><br>`e22/particles_depth.gd` |
| `0035` fix | Compatibility: 3D-шейдеры снова компилируются (clang-format срезал `;` у uniform-блоков) | — |
| `0036` E23 | **Тонмаппер GT7** (Spartan, MIT), зерно, хроматическая аберрация, дисторсия, CAS (`CameraAttributes.image_*`) | <img src="docs/shots/0036.png" height="72"><br>`e23/post.gd` |
| `0037` E20 | **ReSTIR DI**: много ламп с трассированными тенями и свой денойзер (`Light3D.light_restir`, `Environment.restir_*`) | <img src="docs/shots/0037.png" height="72"><br>`e20/restir.gd` |
| `0038` E24a | **AMD FSR 3.1** (FidelityFX SDK 1.1.4, MIT), `Viewport.SCALING_3D_MODE_FSR3` | <img src="docs/shots/0038.png" height="72"><br>`e24/fsr3.gd` |
| `0039` E24b | **Генерация кадров FSR 3** (`Viewport.frame_generation` с FSR3; Vulkan + V-Sync; D3D12 — с патча E24c `0080`) | <img src="docs/shots/0039.png" height="72"><br>`e24/fg.gd` |
| `0040` fix | Материал больше не пропадает, если RD-текстуру под его `Texture2DRD` удалили | `fixes_e2e/freed_rd_texture.gd` |
| `0041`–`0043` E20b–d | **Трассированные тени солнца и луны**, в том числе на воде E4 и только за каскадами (`DirectionalLight3D.restir_shadow_mode`) | <img src="docs/shots/0041.png" height="72"><br>`e20/sun_shadow.gd` |
| `0044`–`0046` E25a–c | **Статика на GPU**: пачки, отбор по камере, отсечение закрытого, LOD и дальность видимости по экземпляру (`GeometryInstance3D.gpu_static`); исправление стока: indirect MultiMesh с LOD читал за краем буфера | <img src="docs/shots/0044.png" height="72"><br>`e25/gpu_static.gd`, `e25/gpu_occlusion.gd`, `e25/gpu_lod.gd` |
| `0047` F1 F3 M1–M3 | **GTAO с толщиной** (`Environment.ssao_gtao_thickness`), **цветокоррекция** (`Environment.color_grading_*`), **материалы CoD WWII**: многократный диффуз, микротени, multi-bounce AO (`rendering/shading/overrides/*`, вкл. по умолчанию) | <img src="docs/shots/0047.png" height="72"><br>`f/gtao_thickness.gd`, `f/shading.gd` |
| `0048` M4 M5 M6 M8 F4 F5 F6 | **Блеск ткани** (`sheen_*`, `SHEEN`), **тонкая плёнка** (`iridescence_*`, `IRIDESCENCE*`), **физическое преломление** (`refraction_physical`, IOR, толщина, поглощение), RNM для detail normal, F0 металлов (`get_metal_albedo`), высота и впадины из normal map (`Image.normal_map_to_height/_cavity`), сглаживание бликов под апскейлером; исправление 0047 на Mobile | <img src="docs/shots/0048.png" height="72"><br>`m/materials.gd` |
| `0049` F3b E20e | **Ночное зрение** в цветокоррекции (`color_grading_night_vision*`, сдвиг Пуркинье); **альфа-тест в трассированных тенях** (листья-карточки, сетки) и `raytracing_opacity` для лучей теней ReSTIR и солнца; узлы VisualShader для `SHEEN*` / `IRIDESCENCE*`; исправление `wcsncpy` в бэкенде FSR 3 | <img src="docs/shots/0049.png" height="72"><br>`e20/alpha_shadow.gd` |
| `0050` fixes | Взаимная блокировка при старте: компиляция вариантов шейдеров и пайплайнов (сток) | — |
| `0051` F2 | **DOF сбором** (gather): два слоя, тайлы CoC, без ореолов вокруг резкого, передний план размывается поверх того, что за ним, боке-диски бликов (`depth_of_field_mode`, по умолчанию) | <img src="docs/shots/0051.png" height="72"><br>`f/dof.gd` |
| `0052` F3c | **Цветокоррекция, инструменты**: микшер каналов, контраст вокруг среднего серого, вибранс, кривые по каналам | <img src="docs/shots/0052.png" height="72"><br>`f/color_grading.gd` |
| `0053` fixes | Мягкие тени солнца (PCSS) без ореола и с ужесточением у основания; поле `EditorDock` | — |
| `0054` G1a | **Карта сверху и затенение неба** под крышами, палубами, мостами (`Environment.overhead_map_*`) | <img src="docs/shots/0054.png" height="72"><br>`g/overhead_map.gd` |
| `0055` G1b | Встроенные `SKY_OCCLUSION` и `OVERHEAD_COVER` в шейдерах и VisualShader | <img src="docs/shots/0055.png" height="72"><br>`g/overhead_builtins.gd` |
| `0056` G1c | Столкновение частиц с картой сверху (`GPUParticles3D.collision_overhead_map`) | `g/overhead_particles.gd` |
| `0057` G2 | **Экспозиция по гистограмме** (`CameraAttributes.auto_exposure_mode`) | <img src="docs/shots/0057.png" height="72"><br>`g/auto_exposure.gd` |
| `0058` G3 | **Объёмы отсечения света** (`Light3D.clip_volume_*`) | <img src="docs/shots/0058.png" height="72"><br>`g/light_clip.gd` |
| `0059` G4 | **Мокрые материалы** (`Environment.wetness`, `BaseMaterial3D.wetness_*`) | <img src="docs/shots/0059.png" height="72"><br>`g/wetness.gd` |
| `0060` G5a | **Фальшивые интерьеры за окнами** (`BaseMaterial3D.interior_*`): комнаты из атласа в правильной перспективе без геометрии, свет в окнах ночью | <img src="docs/shots/0060.png" height="72"><br>`g/interior.gd` |
| `0061` G5b | **Box-импостеры**: дальняя модель рисуется своей коробкой; на гранях цвет, нормали и рельеф из атласа, параллакс ведёт луч в рельеф (верный силуэт и параллакс под любым углом, глубина для пересечений и теней). Запекатель `BoxImpostorBaker` и пункт Project > Tools > Bake Box Impostor | <img src="docs/shots/0061.png" height="72"><br>`g/box_impostor.gd` |
| `0062` G5c | **Box-импостеры по визуальной оболочке**: луч идёт через коробку и проверяет рельефы всех граней сразу, поэтому вогнутые углы (Г-образные здания, ниши) и стены, которые одна грань видит ребром, верны. Включено по умолчанию (`BoxImpostorBaker.hull`) | <img src="docs/shots/0062.png" height="72"><br>`g/box_impostor.gd` |
| `0063` G6 | **Плоские отражения**: зеркальная камера снимает сцену (сырой HDR, отсечение по плоскости аппаратными clip distances), поверхности плоскости читают снимок в экранных координатах — зеркала, стёкла, мокрая палуба, тихая вода без RT. `PlanarReflection3D`, `REFLECTION` | <img src="docs/shots/0063.png" height="72"><br>`g/planar_reflection.gd` |
| `0064` G7 | **Тесселяция и смещение**: сетка один раз дробится до заданной длины ребра (без T-стыков, по желанию сглаживание Phong), вершинный шейдер смещает её по карте высот, нормаль рельефа считается попиксельно, LOD строятся по смещённой форме и огрубляют сетку с расстоянием, не теряя рельефа. `BaseMaterial3D.displacement_*`, `MeshTessellator`, MeshInstance3D > Mesh > Tessellate Mesh... | <img src="docs/shots/0064.png" height="72"><br>`g/displacement.gd` |
| `0065` G4b | **Снег**: снег мира ложится на обращённое вверх (с учётом карты нормалей), до предельного уклона, сначала в низины карты высот, не под навесом; мокрость и снег теперь и в Compatibility. `Environment.snow`, `SNOW`, `BaseMaterial3D.snow_*` | <img src="docs/shots/0065.png" height="72"><br>`g/snow.gd` |
| `0066` G7b | **Возможности форка в VisualShader**: узлы Displace (смещение) и HeightNormal (нормаль рельефа), выход Reflection (G6), входы wetness и snow | <img src="docs/shots/0066.png" height="72"><br>`g/displacement.gd` |
| `0067` G5d | **Шторы и жалюзи** в окнах фальшивых интерьеров: задёрнуты / опущены на случайную долю, подсвечены комнатой. `BaseMaterial3D.interior_curtains` / `_blinds` / `_curtain_color` | <img src="docs/shots/0067.png" height="72"><br>`g/interior.gd` |
| `0068` G6b | **PlanarReflection3D в редакторе**: гизмо с ручками размера, превью отражения камерой редактора (сцена не меняется); вне кадра отражение не рисуется. `is_in_view` | — |
| `0069` G7c | **Мип смещения** для раздробленной сетки (≈ тексель на ребро), ставится в Tessellate Mesh. `MeshTessellator.get_displacement_texture_lod` | <img src="docs/shots/0069.png" height="72"><br>`g/displacement.gd` |
| `0070` E13b | **Hi-Z пирамида кадра** для эффектов и отбора на GPU: все мипы диапазона глубины (дальняя, ближняя), строится по запросу. `RenderSceneBuffersRD.get_hiz` | <img src="docs/shots/0070.png" height="72"><br>`g/hiz.gd` |
| `0071` E14c | **Второй vec4 своих данных** на экземпляр MultiMesh (`INSTANCE_CUSTOM2`); исправлена ошибка E10 в Compatibility. `MultiMesh.use_custom_data2` | <img src="docs/shots/0071.png" height="72"><br>`g/custom_data2.gd` |
| `0072` G5e | **Октаэдрические импостеры с глубиной** (краны, мачты, суда): один квад, три кадра с трассировкой глубины, свет по нормалям, настоящая глубина и тени; запекание в редакторе. `OctahedralImpostorBaker`; исправлена глубина импостеров G5b в Compatibility | <img src="docs/shots/0072.png" height="72"><br>`g/octahedral_impostor.gd` |
| `0073` E10c | **Прокрутка каскадов кэша теней солнца**: сдвинувшийся с камерой каскад не перерисовывается — кэш сдвигается, рисуются только открывшиеся полосы; картинка та же. `rendering/lights_and_shadows/directional_shadow/cache_scrolling` | <img src="docs/shots/0073.png" height="72"><br>`e10/shadow_scroll.gd` |
| `0074` | Исправления: сборка тестов под Windows (макросы `near` / `far`) | — |
| `0075` E5d | **Трассировка лучей на D3D12** (DXR 1.1): трассировка пути, DDGI, ReSTIR и тени лучами — как на Vulkan. Основа — PR апстрима #118654 (новая Mesa), буферы мешей — массив storage-буферов вместо адресов, bindless-текстуры и «водопад» неоднородных индексов на D3D12. `RenderSceneBuffersRD.get_raytracing_geometry_buffers` | `e12/*.gd, e20/*.gd (D3D12)` |
| `0076` E7b | **Mesh/task-шейдеры на D3D12** (mesh shader tier 1, SM 6.5): стадии mesh-конвейера — SPIR-V → HLSL (SPIRV-Cross) → DXIL (DXC, `dxcompiler.dll` рядом с exe), `DispatchMesh` и `ExecuteIndirect`. `install_d3d12_sdk_windows.py` скачивает DXC, сборка кладёт `dxcompiler.dll` / `dxil.dll` в `bin` | `e7/mesh_shader.gd (D3D12)` |
| `0077` | Исправление: сборка D3D12 останавливается, если Mesa NIR — не сборка с трассировкой лучей (`raytracing-rel`; со стоковой 25.3 движок собирался, но падал на компиляции шейдеров трассировки). `build_windows.bat` сам переустанавливает Mesa и DXC, если их нет | — |
| `0078` | Исправление: тест E7b грузит системный `d3d12.dll` (`%WINDIR%\System32`), иначе — рядом с exe | — |
| `0079` | Исправление: при смене библиотек Mesa NIR exe перелинковывается (MSVC передаёт библиотеки в LINKFLAGS, SCons не видел зависимости — exe оставался собранным со стоковой Mesa и падал на шейдерах ray query) | — |
| `0080` E24c | **Генерация кадров FSR 3 на D3D12**: второй показ swap chain в драйвере D3D12; сэмплеры FidelityFX перенесены с привязок 1000/1001 на 900/901 (на D3D12 привязка ≥ 1000 не кодируется в регистр — апскейлер FSR 3 падал при компиляции шейдеров), контейнер D3D12 даёт ошибку вместо падения. Тест — `tests/mariner/test_mariner_e24c.cpp` | `e24/fg.gd (D3D12)` |
| `0081` | Исправление E24c: на ПК (RTX 2070) генерация кадров на D3D12 через несколько секунд роняла устройство (`0x887A0005`) — обычный кадр рисовался в следующий back buffer, а DXGI синхронизирует запись GPU только с текущим. Теперь кадр рисуется в промежуточную текстуру и после первого `Present` копируется в новый текущий back buffer | — |
| `0082` | Исправление: версия файлов кэша шейдеров 5 — E5d поднял версию контейнера шейдера, а кэш, записанный старой сборкой, давал по три ERROR «Unsupported version in shader container» на каждый шейдер (потом шейдер всё равно пересобирался). Теперь старый кэш — тихий промах | — |
| `0083` AA1 | **Аналитический край альфа-выреза** (`BaseMaterial3D.ALPHA_ANTIALIASING_FRINGE`, `render_mode alpha_fringe`, Forward+): полностью покрытая середина — непрозрачно, край — смешиванием в прозрачном проходе, вдали — доля из мипа (дальняя трава не исчезает). Без MSAA и истории; с FSR 3.1 — лучшая связка стенда AA. Тесты — `tests/mariner/test_mariner_aa1.cpp`, `tests/aa/fringe.gd` | <img src="docs/shots/0083.png" height="72"><br>`aa/fringe.gd` |
| `0084` AA2 | **Маска альфы — поле расстояний** (`BaseMaterial3D.alpha_mask_mode`: альбедо / SDF / MSDF, `alpha_mask_texture`; `BaseMaterial3D.bake_alpha_mask()` — запекание из альфы через msdfgen). Трассировка пути (фоторежим), DDGI и ReSTIR проверяют ту же маску: контур листа острый при увеличении. Тесты — `test_mariner_aa1.cpp` (AA2), `tests/e12/pt_mask.gd` | <img src="docs/shots/0084.png" height="72"><br>`aa/fringe.gd` |
| `0085` AA3 | **Сглаженные провода** (`BaseMaterial3D.wire_antialiasing` при `TRANSPARENCY_ALPHA`, провода Перссона): цилиндр вдоль локальной Y тоньше пикселя рисуется в полпикселя с прозрачностью по недостающей толщине, край — аналитическое покрытие. Такелаж и леера не рвутся в точки и не мерцают. Все три рендера. Тесты — `test_mariner_aa1.cpp` (AA3), `tests/aa/wires.gd` | <img src="docs/shots/0085.png" height="72"><br>`aa/wires.gd` |
| `0086` AA4 | **Кайма на Mobile, порог селектора**: `ALPHA_ANTIALIASING_FRINGE` / `render_mode alpha_fringe` и в рендере Mobile (как в Forward+); переход к альфе мипа — на уровнях 0…2 (листья 0.083 → 0.079). Тесты — `test_mariner_aa1.cpp` (AA4), `tests/aa/fringe.gd` (Forward+ и Mobile); `run_e2e.ps1 -Method mobile` | <img src="docs/shots/0086.png" height="72"><br>`aa/fringe.gd` |
| `0087` GB1 | **Тонкий G-буфер**: предпроход Forward+ по запросу (`CompositorEffect.needs_gbuffer`, декали) пишет альбедо и класс поверхности (`BaseMaterial3D.surface_class`, `SURFACE_CLASS`). Тесты — `test_mariner_gb1.cpp` (GB1), `tests/gb/gbuffer.gd` | <img src="docs/shots/0087.png" height="72"><br>`gb/gbuffer.gd` |
| `0088` GB2–GB3 | **Декали поверхности** (`render_mode surface_decal`): следы, колеи, воронки меняют под собой высоту (нормаль), мокрость, шероховатость и цвет любой поверхности; высоты перекрытий складываются, отклик — по классу поверхности. Тесты — `test_mariner_gb1.cpp` (GB2), `tests/gb/decals.gd` | <img src="docs/shots/0088.png" height="72"><br>`gb/decals.gd` |
| `0089` G4c | **Плёнка воды** (`WET_FILM`): материал пишет долю микрорельефа под водой; Forward+ после фрагмента сглаживает шероховатость, как вода на шершавом: ×0.45 в пределах 0.06…0.25, к горизонту до 0.04 (Френель). Мокрость декалей идёт через ту же модель. Тест — `test_mariner_g4c.cpp` | <img src="docs/shots/0089.png" height="72"><br>`g/wetness.gd` |
| `0090` L1 | **Экранные зонды DDGI** (`Environment.ddgi_screen_probes_enabled`): зонд на каждые 16 (8) пикселей видимой поверхности, лучи по TLAS, попадания берут освещённый кадр прошлого кадра; контактный отражённый свет и затенение неба поверх сеток DDGI. Попутно DDGI снова работает на D3D12 стенда (vkd3d). Тесты — `test_mariner_l1.cpp`, `tests/e12/screen_probes.gd` | <img src="docs/shots/0090.png" height="72"><br>`e12/screen_probes.gd` |
| `0091` L2 | **Отражения**: трассированные глянцевые до `Environment.ddgi_reflections_max_roughness` (луч на 2×2 пикселя, накопление и фильтр вдоль поверхности) и блик шероховатых поверхностей из экранных зондов вместо неба. Тесты — `test_mariner_l1.cpp` (L2), `tests/e12/reflections.gd` | <img src="docs/shots/0091.png" height="72"><br>`e12/reflections.gd` |
| `0092` V1 | **Кластерный LOD — DAG кластеров** (`ArrayMesh.build_cluster_lod()`): кластеры по 128 треугольников, группы упрощаются уровень за уровнем с замком границ; любой порог ошибки режет сетку без дыр. Данные сохраняются с сеткой; рисование — V2. Тест — `test_mariner_v1.cpp` | — |
| `0093` V5-T1 | **Программный растеризатор — буфер видимости** (`MultiMesh.software_raster`): мелкие треугольники камней растеризуются compute (рёберные функции, атомики глубины и данных) в текстуры вьюпорта `mariner_swraster`; аппаратные проходы камеры такой MultiMesh пропускают. Цвет по буферу — V5-T2. Тесты — `test_mariner_v5.cpp`, `tests/v5/sw_raster.gd` | <img src="docs/shots/0093.png" height="72"><br>`v5/sw_raster.gd` |
| `0094` V5-T2 | **Цвет по буферу видимости** (`render_mode visibility_resolve`): программно растеризованные камни красятся обычным материалом Godot — прямоугольник объекта в предпроходе и непрозрачном проходе, атрибуты пикселя из буфера видимости, дальше свет, тени, GI, туман как у любой поверхности. Тесты — `test_mariner_v5.cpp`, `tests/v5/sw_resolve.gd` | <img src="docs/shots/0094.png" height="72"><br>`v5/sw_resolve.gd` |
| `0095` V5-T3 | **Раздел по размеру на экране**: indirect MultiMesh с `software_raster` и отбором камеры (E25a) отдаёт программному растеризатору только экземпляры до 32 пикселей (уже отобранные по фрустуму и Hi-Z), остальные рисует сетками с LOD. Тесты — `tests/v5/sw_split.gd`, стенд `tests/v5/bench/split_bench.gd` | <img src="docs/shots/0095.png" height="72"><br>`v5/sw_split.gd` |
| `0096` V2 | **Кластерный LOD на GPU**: у `MeshInstance3D` с данными `build_cluster_lod()` каждый кадр compute выбирает срез DAG по ошибке на экране (`mesh_lod_threshold` пикс.) — список камеры (в фрустуме) и теней (весь срез), рисование обычной поверхностью через indirect. Тест — `tests/v2/cluster_lod.gd` | <img src="docs/shots/0096.png" height="72"><br>`v2/cluster_lod.gd` |
| `0097` V3 | **Кластерный LOD в тенях**: у каждого прохода тени свой срез DAG — ошибка меньше текселя его карты (каскады — в мировых единицах, кэш E10 верен), отбор по его плоскостям, в т. ч. для сеток вне кадра; все срезы в общем индексном буфере (подсчёт, диапазоны, запись на GPU). Тест — `tests/v2/cluster_shadow.gd` | <img src="docs/shots/0097.png" height="72"><br>`v2/cluster_shadow.gd` |
| `0098` V4 | **Подгрузка кластерного LOD**: `rendering/mesh_lod/cluster_streaming/pool_size_mb` — кластеры сеток в общем пуле на GPU, страницы (группы DAG) грузятся по запросам выборки (асинхронная обратная связь, бюджет на кадр), корни всегда в пуле, вытеснение по давности; пока страницы нет — рисуется грубый предок, без трещин. `RenderingServer.cluster_streaming_get_stats()`. Тест — `tests/v4/cluster_stream.gd` | <img src="docs/shots/0098.png" height="72"><br>`v4/cluster_stream.gd` |
| `0099` | Редактор: `EditorNode::is_cmdline_mode()` без узла редактора — режим командной строки. Убирает `"singleton" is null` и предупреждение `Thread` при первом `--import` | импорт любой папки (`-- import`) |
| `0100` V5a | **Программный растеризатор в тенях**: indirect MultiMesh с `software_raster` и `indirect_shadow_culling` — в каскадах солнца и карте объекта (судна) экземпляры до 32 текселей рисуются программно, глубина переносится в карту тени; остальные сетками. Тест — `tests/v5/sw_shadow.gd`, стенд `split_bench.gd -- shadow_cull=1` | <img src="docs/shots/0100.png" height="72"><br>`v5/sw_shadow.gd` |
| `0101` | V5a: перенос глубины в карту тени читает временную текстуру как обычную (`texelFetch`), а не как storage image — на D3D12 storage image во фрагментном шейдере ломал список команд (устройство терялось) | — |
| `0102` | D3D12, отладка: с `--gpu-validation` сообщения слоя отладки D3D12 печатаются в лог после закрытия каждого списка команд (раньше уходили только в отладчик) | — |
| `0103` | V5a: временная текстура и счётчики теней очищаются compute-шейдером (`sw_raster_clear.glsl`), а не `texture_clear()` — повторная очистка текстуры в одном списке команд на D3D12 давала неверный барьер, список не закрывался, устройство терялось | — |
| `0104` | D3D12: барьер, у которого стадии не подходят к доступу, сохраняет доступ (раньше становился COMMON — глобальный барьер из COMMON в чтение шейдером недопустим, список команд не закрывался). V5a: число экземпляров — из счётчиков отбора, а не из команд рисования; счётчики теней — сразу в буферах вьюпорта | — |
| `0105` | V5a: текстура счётчиков теней во вьюпорте создаётся с `CAN_COPY_TO` — её очистка при создании давала 2 ошибки на прогон `sw_shadow` | — |
| `0106` | V5: частицы больше не спрашиваются как MultiMesh программного растеризатора — с `0093` сцены частиц печатали ~1000 ошибок `Parameter "multimesh" is null` за прогон (найдено прогоном всех e2e-сцен со снимками) | `e22/particles_depth.gd`, `g/overhead_particles.gd` |
| `0107` | V5-T2: буфер прямоугольников объектов программного растеризатора — свой у каждого вьюпорта (один общий на все вьюпорты кадра: очистка следующего вьюпорта гонялась на GPU с рисованиями предыдущего — пустой программный вид UV в `sw_resolve` на ПК, изредка). Тест `e19/drs.gd`: при смене частот GPU замер повторяется | `v5/sw_resolve.gd`, `e19/drs.gd` |

## DLSS (патч E2)

* Включение: `get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_DLSS` (или настройка проекта
  `rendering/scaling_3d/mode` = «NVIDIA DLSS»). Качество задаёт `scaling_3d_scale`: DLSS берёт ближайший свой режим —
  `1.0` DLAA (только сглаживание), `0.66` Quality, `0.58` Balanced, `0.5` Performance, `0.33` Ultra Performance.
  TAA при DLSS выключается само (как при FSR2). Пресет — `rendering/streamline/dlss_preset` (`?` = на выбор драйвера;
  `K`/`J` — трансформер), лог Streamline — `rendering/streamline/streamline_log`.
* Проверка из GDScript (на стоковом Godot класса нет, поэтому через `Engine`):
  ```gdscript
  var sl = Engine.get_singleton("Streamline") if Engine.has_singleton("Streamline") else null
  var dlss_ok: bool = sl != null and sl.get_capability(0)  # Streamline.STREAMLINE_CAPABILITY_DLSS
  ```
  Значение известно после создания устройства (в любом `_ready()`). `false`, если: не Windows, Compatibility/Mobile,
  OpenGL, нет DLL, не NVIDIA RTX / старый драйвер.
* Если DLSS недоступен, а режим выбран, — предупреждение в лог и **билинейное масштабирование** (TAA, если включён,
  работает). Игре лучше самой выбрать FSR2 при `dlss_ok == false`.
* **DLL рядом с exe** (редактор, шаблоны, экспортированная игра): `sl.interposer.dll`, `sl.common.dll`,
  `sl.dlss.dll`, `nvngx_dlss.dll` (+ для E3: `sl.dlss_g.dll`, `nvngx_dlssg.dll`, `sl.reflex.dll`, `sl.pcl.dll`,
  `NvLowLatencyVk.dll`) — production-сборки из `bin/x64/` релиза Streamline SDK 2.10.0
  (<https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0>, ~200 МБ). `build_windows.bat` сам скачивает архив
  (`fetch_streamline.py`, кэш `mariner/deps/streamline-sdk-v2.10.0.zip`, проверка SHA-256) и кладёт DLL в `mariner/bin`.
  При экспорте игры их нужно положить рядом с exe игры вручную (экспорт Godot их не копирует). Лицензии —
  `streamline.license.txt` (MIT), `nvngx_dlss.license.txt` (распространение DLSS, в т. ч. DLSS-G) и
  `reflex.license.txt` — класть вместе с DLL.
* С Streamline на D3D12 устройство и DXGI создаются через прокси `sl.interposer.dll` (так в форке NVIDIA), Agility
  SDK при этом не используется (системный D3D12). Без DLL всё как раньше.

## Генерация кадров и Reflex (патч E3)

Что перенесено из форка NVIDIA (ветка `worktree-dlss-fg-reflex`, коммиты e1157bf + 60c9f97; ветка стоит на 4.6.3 и
слиянии «pvkk», поэтому вручную): загрузка в Streamline фич PCL, Reflex и DLSS-G — **только для игры** (в редакторе и
менеджере проектов их нет, возможности `false`); `Viewport.frame_generation` → `RenderingServer.viewport_set_frame_generation`
→ флаг буферов рендера (`RenderSceneBuffersConfiguration.use_frame_generation`) → параметр прохода DLSS; настройки
`rendering/streamline/reflex_mode` (0 выкл / 1 низкая задержка / 2 + Boost) и `reflex_frame_limit_us`; PCL-маркеры:
начало/конец симуляции в `Main::iteration`, начало/конец отправки рендера в `RendererCompositorRD::begin_frame/end_frame`,
начало/конец present в драйверах D3D12 и Vulkan; при изменении swap chain (resize) — DLSS-G выключается и включается
снова через 10 кадров; `slReflexSleep` каждый кадр (конец итерации, вместе с новым frame token), пока Reflex включён,
задан лимит кадров или работает DLSS-G; на Vulkan очередь optical flow (без graphics) не создаётся — она нужна
Streamline; PCL-пинг — клавиша F13 (так настроен Reflex) ловится в `DisplayServerWindows` → маркер `ePCLatencyPing` и
событие окна `DisplayServer.WINDOW_EVENT_PCL_PING` (окна его игнорируют). Исправления ветки: Reflex принудительно в
«низкой задержке», пока нужна генерация кадров (иначе пурпурные кадры, `eFailReflexNotDetectedAtRuntime`); DLSS-G
включается только после того, как опции Reflex реально применены (главный поток); без Reflex/PCL генерация не
включается (предупреждение); статус DLSS-G опрашивается каждый кадр, причина сбоя — в лог.

Своё (нет в форке):

* **HUD-less цвет.** В Godot 2D (наш HUD, меню RmlUi, панель погоды, приборы — всё `CanvasLayer` корневого вьюпорта)
  рисуется в тот же render target, что и 3D, после 3D. DLSS-G интерполирует весь кадр swap chain, без HUD-less буфера
  интерфейс «плывёт». Сделано: сразу после `render_camera()` вьюпорта с `frame_generation` (конец
  `RendererViewport::_draw_3d`, т. е. 3D уже окончательно — тонмаппинг, пост-эффекты, эффекты компоновщика; канвасы
  поверх ещё не рисовались; слои фона при `ENV_BG_CANVAS` уже в кадре — это часть сцены) render target копируется
  **тем же blit-шейдером и с теми же параметрами, что потом выводят кадр на экран** (прямоугольник на экране, перевод
  sRGB/HDR, множитель яркости, дебандинг) в текстуру размера и формата swap chain
  (`RendererCompositorRD::frame_generation_capture_hudless`, `RD::screen_get_data_format`), область вне вьюпорта —
  чёрная, как на экране. Текстура тегается `sl::kBufferTypeHUDLessColor` (`eValidUntilPresent`) колбэком графа
  рендера на вьюпорт Streamline, где работает DLSS-G. DLSS-G видит разницу «кадр − HUD-less» как интерфейс и не
  интерполирует его. `kBufferTypeUIColorAndAlpha` **не** тегается: для него 2D пришлось бы рисовать в отдельную
  прозрачную цель с премультиплицированной альфой (канвас-шейдеры, `BackBufferCopy` и чтение экрана в 2D этому не
  поддаются без переделки рендера канвасов) — это следующий шаг, если HUD-less будет мало.
* Генерация кадров — **только вместе с DLSS/DLAA** (включается из прохода DLSS; флаг буферов ставится только в режиме
  DLSS) и только на вьюпорте, выводимом в окно.
* Если вьюпорт с DLSS-G в кадре не прошёл через DLSS (нет камеры, сменили апскейлер, DLSS прогревается, контекст DLSS
  пересоздан при resize) — DLSS-G выключается перед present (проверка в маркере начала present), а не интерполирует
  устаревшие теги. При освобождении контекста DLSS — тоже.
* **Multi Frame Generation**: `rendering/streamline/frame_generation_frames` / `Streamline.STREAMLINE_PARAM_DLSS_G_FRAMES`
  = 1 (2x), 2 (3x), 3 (4x). SDK 2.10.0 это поддерживает (`DLSSGOptions::numFramesToGenerate`); максимум для GPU —
  `DLSSGState::numFramesToGenerateMax` (1 на RTX 40, 3 на RTX 50), запрос обрезается до него; смена на лету — новые
  `slDLSSGSetOptions`.
* HDR-вывод Godot 4.7 — FP16 scRGB, DLSS-G его не поддерживает: при FP16 swap chain генерация кадров не включается
  (предупреждение один раз).

Из GDScript (на стоковом Godot класса/свойства нет — проверять `Engine.has_singleton("Streamline")` и
`ClassDB.class_has_method("Viewport", "set_frame_generation")`):

```gdscript
var sl = Engine.get_singleton("Streamline")
sl.get_capability(1)            # STREAMLINE_CAPABILITY_DLSS_G: DLSS-G + Reflex + PCL загружены и поддерживаются
sl.get_capability(3)            # STREAMLINE_CAPABILITY_REFLEX; 4 - STREAMLINE_CAPABILITY_PCL
get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_DLSS
get_viewport().frame_generation = true
sl.set_parameter(4, 3)          # STREAMLINE_PARAM_DLSS_G_FRAMES: 4x (на RTX 40 будет 2x)
sl.set_parameter(0, 2.0)        # STREAMLINE_PARAM_REFLEX_MODE: STREAMLINE_REFLEX_MODE_LOW_LATENCY_WITH_BOOST
sl.get_parameter(0)             # запрошенный режим; sl.get_reflex_mode() - применённый (с учётом DLSS-G)
sl.is_frame_generation_active() # DLSS-G реально включён (через несколько кадров после запроса)
sl.get_frame_generation_max_frames()  # 0 - неизвестно (до первого включения), 1 - 2x, 3 - до 4x
sl.get_frame_generation_status()      # битовая маска sl::DLSSGStatus, 0 - всё хорошо
```

Игра: Settings → Graphics → «Frame generation» (Off / On 2x / 3x / 4x) и «NVIDIA Reflex» (Off / On / On + Boost),
`scripts/ui/game_settings.gd` (`apply_frame_gen`, `apply_reflex`, `frame_gen_problem`). Без поддержки пункт помечен
«(unavailable)», выбор сбрасывается в Off с пояснением; генерация кадров требует апскейлер NVIDIA DLSS и SDR.

Ограничения: проверено только сборкой и тестами без GPU (на сервере нет видеокарты). DLSS-G требует RTX 40/50,
свежий драйвер и включённое аппаратное планирование GPU (HAGS) в Windows. Перехват swap chain Streamline действует на
все окна (отдельные окна-не-встроенные — без тегов); многопоточный рендер (`thread_model` = Multi-Threaded) не
проверялся — маркеры и опции Reflex вызываются без блокировки, как в форке. В первом кадре после включения DLSS-G тег
HUD-less может прийти раньше включения — этот кадр без HUD-less. Вьюпорты, которые сами по себе выводятся в окно поверх
главного (`viewport_attach_to_screen`), в HUD-less чёрные — DLSS-G считает их интерфейсом.

## Дампы падений GPU (патч E2b)

* SDK Aftermath анонимно не скачивается (developer.nvidia.com, нужен бесплатный аккаунт NVIDIA Developer): скачать
  «Nsight Aftermath SDK» для Windows x64 (форк NVIDIA рассчитан на 2025.5.0.25317) с
  <https://developer.nvidia.com/nsight-aftermath> и положить zip `NVIDIA_Nsight_Aftermath_SDK_*.zip` в `mariner/deps/`
  (или распаковать в `mariner/deps/aftermath/`). `build_windows.bat` (`fetch_aftermath.py`) скопирует заголовки в
  `thirdparty/aftermath/include` форка, а `GFSDK_Aftermath_Lib.x64.dll` — в `mariner/bin`. Без SDK — предупреждение,
  сборка как раньше.
* Включение: запустить редактор или игру с `--debug-shaders` (редактор передаёт флаг запускаемой игре). Без флага
  Aftermath не загружается и ничего не стоит. В консоли: `Aftermath: Output directory -> ...`.
* Куда пишет: `%TEMP%\gdamXXXX.tmp\` (своя папка на каждый запуск): `ГГГГММДД_ччммсс.nv-gpudmp` (открывать в Nsight
  Graphics), рядом `.nv-gpudmp.json` (расшифровка), `*.cso`/`*.spv` (шейдеры) и `shader-*.nvdbg` (отладочная информация).
* Тонкая настройка — переменные окружения `GODOT_AFTERMATH_SHADER_DEBUG_INFO`, `..._RESOURCE_TRACKING`,
  `..._AUTOMATIC_CHECKPOINTS` (Vulkan), `..._CALLSTACK_CAPTURE`, `..._MARKERS` (D3D12) — по умолчанию вкл., `0` —
  выкл.; `GODOT_AFTERMATH_SHADER_ERROR_REPORTING=1` — строгий режим (UB в шейдере = потеря устройства).
* На D3D12 шейдеры идут через spirv→DXIL без отладочной информации — в дампе только инструкции; на Vulkan с
  `--debug-shaders` видны строки GLSL. На D3D12 с DLSS устройство — прокси Streamline; если Aftermath пишет
  «DX12_Initialize failed», ловить падение на Vulkan или без DLL Streamline.
* `--gpu-markers`: имена проходов Godot в Nsight Graphics / PIX / RenderDoc (на D3D12 — PIX-события без
  WinPixEventRuntime, на Vulkan — debug utils).

## Трассировка лучей (патч E5a)

Что было в 4.7.2 и что перенесено. В 4.7.2 в `RenderingDevice` уже есть RT-API (структуры ускорения BLAS/TLAS,
RT-конвейеры, таблицы хитов, `raytracing_list_*`, `SUPPORTS_RAY_QUERY`/`SUPPORTS_RAYTRACING_PIPELINE`, GDScript-привязки)
и заглушки в D3D12/Metal. Но драйвер Vulkan не запрашивал `VK_KHR_ray_query` — `SUPPORTS_RAY_QUERY` всегда `false`.
Из форка перенесено: включение ray query и descriptor indexing на Vulkan; `blas_update` (refit, RD + граф + Vulkan);
массивы текстур переменной длины (`texture2D t[]`, variable descriptor count); TLAS без сброса в write-combined память
по одному экземпляру; индексные буферы как storage; ослабленная проверка индексов BLAS; флаги BDA/AS-input у буферов
мешей, MultiMesh и скиннинга; сбор экземпляров для TLAS в отсечении (по коробке вокруг камеры, и вне кадра);
`RenderRaytracing` — BLAS мешей (кэш), скиннинг (копия вершин + refit), MultiMesh (все экземпляры в одном BLAS
compute-шейдером `multimesh_merge`, refit при изменении; большие — экземпляр TLAS на экземпляр), материалы
(параметры StandardMaterial3D, текстуры в bindless-массив). Не перенесено: трассировщик пути, raygen/hit-шейдеры
материалов (компиляция своих шейдеров в hit-группы), свет, движение (motion), процедурная геометрия (AABB),
RTProceduralInstance3D, Ray Reconstruction. Свои отличия: включение на вьюпорт (а не Environment.pathtracing),
данные экземпляра со слоями и цветом экземпляра MultiMesh, раскладка «без длины» в контейнере шейдеров без смены
формата (length = 0), текстуры для compute — готовый набор uniform.

Включение: настройка проекта `rendering/raytracing/scene_acceleration_structures = true` (перезапуск; буферы мешей
создаются с адресами) и на вьюпорте `raytracing_scene_enabled = true` (также `raytracing_scene_cull_mask` — слои в
TLAS, по умолчанию 1–20; `raytracing_scene_distance` — полуразмер коробки вокруг камеры, 0 = дальняя плоскость
камеры). Выключено — ничего не строится. Только Forward+ на Vulkan с ray query (RTX, RX 6000+, Arc); проверка:
`RenderingServer.get_rendering_device().has_feature(RenderingDevice.SUPPORTS_RAY_QUERY)`. На D3D12 — `false`
(DXR не написан), игра запускается как обычно. Наш проект на Windows по умолчанию на D3D12: для RT — запуск
с `--rendering-driver vulkan`.

Доступ из `CompositorEffect._render_callback` (`RenderSceneBuffersRD`, на стоковом Godot методов нет — через `call()`):

| метод | что |
|---|---|---|
| `has_raytracing_scene()` | TLAS этого кадра построен |
| `get_raytracing_tlas()` | TLAS — `UNIFORM_TYPE_ACCELERATION_STRUCTURE` |
| `get_raytracing_instance_buffer()` | storage, 128 байт на экземпляр TLAS (индекс — `rayQueryGetIntersectionInstanceCustomIndexEXT`): адреса вершин/атрибутов/индексов/данных MultiMesh, раскладка, флаги, слои |
| `get_raytracing_material_buffer()` | storage, 96 байт на экземпляр: альбедо (линейный), текстуры (индексы), эмиссия, шероховатость, металличность, флаги |
| `get_raytracing_instance_count()` | число экземпляров |
| `get_raytracing_texture_uniform_set(shader, set)` | набор с текстурами материалов: единственный binding 0 `uniform texture2D rt_textures[];` |
| `get_raytracing_textures()` | те же текстуры массивом RID |

Раскладка и функции разбора попадания (вершины через `GL_EXT_buffer_reference_uvec2`, нормали, uv, цвет вершин и
экземпляра MultiMesh, материал) — `shaders/rt/rt_scene.glsl.inc` (наборы: set 0 — binding 0 TLAS, 1 экземпляры,
2 материалы; текстуры — отдельный set). Маска луча: биты 0–6 — слои 1–7, бит 7 — слои 8–20. Прозрачные
поверхности в TLAS не попадают; с alpha scissor — не «opaque» (кандидаты), остальные — opaque. Для ShaderMaterial
параметры берутся по именам (`albedo`, `roughness`, `metallic`, `emission`, `texture_albedo`, `use_vertex_color`) —
код шейдера на попадании не выполняется. Море смещается в вершинном шейдере (FFT) — в TLAS его быть не должно:
слой, не входящий в `raytracing_scene_cull_mask` (отладка Ctrl+F4 переносит море на слой 20).

Проверка: в игре **F4** — отладочный вид (`scripts/render/rt_debug_effect.gd`, `shaders/rt/rt_debug.glsl`): луч
из камеры через каждый пиксель — нормали → экземпляры TLAS (цвета) → расстояние → альбедо → свет с RT-тенями →
выкл. На экране — число экземпляров TLAS; без поддержки — причина (не наша сборка, D3D12, нет ray query, выключена
настройка).

## Поздний непрозрачный проход (патч E4)

Задача — вода с толщей (поглощение, преломление, корпус под ватерлинией) читает кадр и глубину за собой, поэтому
в стоковом Godot она обязана быть прозрачной: нет глубины для частиц/тумана/эффектов, нет нормалей (GTAO у
ватерлинии), векторов движения (частично чинил E1), а стёкла мостика читают снимок кадра без моря — отсюда
переключение на непрозрачную воду на пороге рубки.

Как устроено (Forward+, `render_forward_clustered.cpp`):

1. Шейдер с `render_mode opaque_late` (флаг `uses_opaque_late`) не уходит в прозрачный проход из-за чтения экрана,
   глубины или нормалей; поверхность получает флаг `FLAG_PASS_OPAQUE_LATE` и при заполнении списков идёт в свой
   список `RENDER_LIST_OPAQUE_LATE` (не в предпроход глубины, не в непрозрачный и не в проход движения).
2. После непрозрачного прохода и прохода движения, если список не пуст: копия цвета (`get_internal_texture`) и
   глубины (R32F) в `render_buffers/opaque_late_color` и `opaque_late_depth` (полный размер, 1 мип).
3. Предпроход глубины поздних поверхностей в тот же буфер глубины (+ normal_roughness / voxel GI, если включены).
4. Проход цвета поздних поверхностей в обычный буфер кадра (с векторами движения и отдельным бликом, если есть);
   `hint_screen_texture` / `hint_depth_texture` (привязки 24/25) — копии из п. 2. SSAO/SSIL/SSR для них выключены
   (они посчитаны до непрозрачного прохода без поздней геометрии).
5. Дальше всё как было: эффекты `POST_OPAQUE`, небо, `POST_SKY`, снимок кадра/глубины для прозрачных (уже с
   поздними поверхностями), прозрачный проход, `POST_TRANSPARENT`.

Ограничения: с MSAA 3D и в зондах отражений отдельного прохода нет — поздние поверхности рисуются с обычными
непрозрачными, их чтение экрана недостоверно (предупреждение один раз). В снимке нет неба и не сложен отдельный
блик (separate specular, когда включены SSR/SSS). Mobile и Compatibility режим знают, но игнорируют: материал со
чтением экрана там прозрачный, как в стоке.

Доступ из `CompositorEffect._render_callback` (на стоковом Godot методов нет — проверять
`ClassDB.class_has_method("RenderSceneBuffersRD", "has_opaque_late_textures")` и звать через `call()`):

| метод | что |
|---|---|---|
| `has_opaque_late_textures()` | в этом кадре был поздний проход, снимок действителен |
| `get_opaque_late_color(view)` | цвет сцены перед поздним проходом (HDR, внутреннее разрешение) |
| `get_opaque_late_depth(view)` | глубина сцены без поздних поверхностей (R32F, те же значения, что `get_depth_layer`) — с `get_depth_layer` даёт толщину воды на пиксель |

Игра: `EngineFeatures.opaque_late` (сборка Mariner + метод выше + Forward+) добавляет в
`shaders/engine_features.gdshaderinc` `#define MARINER_OPAQUE_LATE`; `ocean_fft_clear.gdshader` тогда
`render_mode ..., depth_draw_opaque, opaque_late`, а `main.gd` держит толщу воды везде (без щелчка на пороге рубки).
Не сделано из E4: рисование выбранной геометрии в свои цели из эффекта (маски мокрой палубы).

## Асинхронный compute (патч E6)

Задача — FFT моря, брызги и другие compute-шаги считать на **второй очереди GPU** (только compute) параллельно с
графикой основной очереди: на GPU с асинхронными очередями (NVIDIA Turing+, AMD GCN/RDNA, Intel Arc) compute
заполняет простаивающие блоки, пока основная очередь занята растеризацией/тенями/постобработкой.

В 4.7.2 было: одна основная очередь (графика + compute), очередь показа и очередь копирования для загрузок
(transfer workers); граф команд (`RenderingDeviceGraph`) переупорядочивает команды кадра и ставит барьеры; драйверы
уже умели создавать очереди любого семейства (на D3D12 — DIRECT/COMPUTE/COPY). В апстриме асинхронного compute нет
(есть только PR #87590 / #90400 про очередь копирования), в форке NVIDIA — тоже.

### Как устроено

* Второй граф `async_graph` (тот же класс, флаг «compute-очередь») и своя очередь: семейство с compute, отличное от
  основного (Vulkan — с наименьшим набором флагов: на NVIDIA это семейство «compute + transfer», на AMD — «async
  compute»; D3D12 — `D3D12_COMMAND_LIST_TYPE_COMPUTE`). На кадр — свой пул/буфер команд, fence и пара меток времени.
* Работа между `async_compute_begin()` и `async_compute_end()` записывается во второй граф; в конце кадра он
  записывается **перед** основным и отправляется первым:

  ```
  основная:  ... | кадр N-1 |──signal M(N-1)──| кадр N ................ |──signal M(N)──| кадр N+1 (ждёт A(N)) ...
  async:                    wait M(N-1) → | async N |──signal A(N)
  ```

  Работа кадра N ждёт конца кадра N-1 основной очереди (то, что та читала, можно переписать) и идёт параллельно
  кадру N; основная очередь кадра N+1 ждёт её (результаты — для **следующего** кадра). Timeline-семафоры (Vulkan 1.2,
  `VK_KHR_timeline_semaphore` в ядре; D3D12 — `ID3D12Fence` со значениями), CPU ждёт fence кадра перед повторным
  использованием его буферов команд, загрузок (`*_get_data_async`) и отложенных удалений.
* Трекеры ресурсов общие для обоих графов (состояния/раскладки текстур переходят из графа в граф в порядке вызовов,
  он же порядок на GPU); номера «кадров» графов уникальны, поэтому трекер, которым пользовался другой граф, всегда
  «устаревший» — индексы команд не путаются. Барьеры compute-очереди: стадии графики (из прошлого использования на
  основной очереди) → `ALL_COMMANDS`, доступы графики отбрасываются — видимость уже дал семафор.
* **Безопасность (откат вместо зависания/порчи).** Работа из области уходит во вторую очередь, только если все её
  ресурсы созданы с флагом асинхронного compute, в этом кадре не создан ни один её набор uniform (загрузки его
  ресурсов ждёт только основная очередь), нет незавершённых загрузок и обязательной первой очистки, и основная
  очередь в этом кадре эти ресурсы ещё не трогала. Иначе — тихо на основную очередь (ошибки использования — одно
  предупреждение). Compute-список в области записывается и проигрывается в нужный граф при `compute_list_end()`
  (тогда все его ресурсы известны; ошибки проверки — тоже там). Если основная очередь **после** второй тронула её
  ресурс в том же кадре — основная очередь этого кадра ждёт всю асинхронную работу кадра (правильно, но без
  перекрытия; счётчик `serialized`). Отрисовка и трассировка лучей в области — всегда на основной очереди.

### Драйверы

* **Vulkan:** включается `timelineSemaphore` (устройство 1.2+); ожидания/сигналы timeline к следующей отправке очереди
  (`VkTimelineSemaphoreSubmitInfo`); текстуры и буферы с флагом создаются `VK_SHARING_MODE_CONCURRENT` для семейств
  основной, асинхронной и transfer-очереди (без передачи владения), промежуточные буферы загрузки/чтения — тоже.
  Метки времени — если `timestampValidBits` семейства > 0.
* **D3D12:** очередь COMPUTE, fence — timeline. С enhanced barriers раскладки идут из графа как есть (общие для
  direct и compute очередей: `SHADER_RESOURCE`, `UNORDERED_ACCESS`, `COPY_*`, `COMMON`). Со старыми барьерами
  (`ResourceBarrier`; так при Streamline/без Agility SDK) состояния ведёт драйвер: ресурсы с флагом в конце **каждого**
  списка команд переводятся в `COMMON` — compute-список не умеет `PIXEL_SHADER_RESOURCE`, а отслеживаемое состояние
  должно совпадать с тем, что видит GPU.
* Metal, GPU без отдельного compute-семейства (часть встроенных), Vulkan < 1.2, локальные `RenderingDevice`,
  настройка выкл — второй очереди нет, всё как раньше (`async_compute_get_info()["reason"]` — почему).

### API (GDScript)

На стоковом Godot методов нет — проверять `ClassDB.class_has_method("RenderingDevice", "async_compute_begin")`
(`EngineFeatures.async_compute`) и звать через `call()`; флаги — `EngineFeatures.tex_async_bit` / `buf_async_bit`
(0 на стоке).

| что | |
|---|---|---|
| `TEXTURE_USAGE_ASYNC_COMPUTE_BIT` (8192) | текстуру может использовать вторая очередь; нельзя вместе с attachment/transient/MSAA (флаг снимается с предупреждением) |
| `BUFFER_CREATION_ASYNC_COMPUTE_BIT` (16) | то же для `storage_buffer_create`, `uniform_buffer_create`, `vertex_buffer_create` |
| `async_compute_begin() -> bool` / `async_compute_end()` | область (поток рендера); `true` — работа пойдёт во вторую очередь; незакрытая область закрывается в конце кадра с предупреждением |
| `async_compute_is_supported()` | очередь создана: отдельное семейство compute, timeline-семафоры, настройка вкл, не локальное устройство |
| `async_compute_set_enabled(bool)` / `async_compute_is_enabled()` | переключение на лету (любой поток) — для настройки игрока |
| `async_compute_is_active()` | supported и enabled |
| `async_compute_get_info()` | `supported`, `enabled`, `active`, `reason`, `timestamps`; за прошлый кадр — `lists_async`, `lists_main`, `ops_async`, `ops_main`, `dispatches_async`, `submitted`, `serialized`, `gpu_time_usec`; с начала — `total_*`, `serialized_frames`, `last_fallback`, `fallbacks` (причины: `resource_not_shared`, `unsupported_resource`, `new_uniform_set`, `pending_upload`, `used_by_main_queue`, `disabled`, `unsupported`) |
| `rendering/rendering_device/async_compute` | настройка проекта (true, перезапуск) |

Правило для своих шагов: результат, который основная очередь читает в кадре N, вторая должна была записать в
кадре N-1 (двойная буферизация), а в кадре N писать в другой буфер.

```gdscript
var rd := RenderingServer.get_rendering_device()
var async: bool = rd.call("async_compute_begin")     # на стоковом Godot - не звать (см. выше)
var cl := rd.compute_list_begin()
...                                                  # ресурсы - с флагами асинхронного compute
rd.compute_list_end()
rd.texture_get_data_async(tex, 0, callback)          # чтение - тоже во второй очереди
rd.call("async_compute_end")
```

### Игра

* **FFT моря** (`scripts/ocean/ocean_fft.gd`): при активной второй очереди весь шаг (спектр → эволюция → IFFT →
  сборка → мипы, копии для физики и их чтение) кадра N идёт во вторую очередь в рабочие текстуры
  `_work[N % 2]` на время следующего кадра (`render_time() + delta`), а в начале кадра N+1 основная очередь копирует
  их в `disp/deriv` (RID не меняются: их держат шейдер моря, эффекты подводного вида, отскоки, жидкость), после
  копии «прошлого кадра» для векторов движения (E1). Без второй очереди — как было, в кадре.
* **Брызги** (`scripts/fx/water_particles.gd`): выпуск, шаг, обнуление и чтение попаданий в стёкла — во второй
  очереди; после шага состояние копируется в `_pos_draw/_vel_draw[N % 2]` — их и рисует материал в кадре N+1. Высоты
  моря — из рабочих текстур FFT того же кадра (`OceanFFT.work_disp(parity)`).
* Не перенесены: **облака** (`cloud_renderer.gd`) — экранная текстура для неба этого же кадра + Hi-Z этого кадра
  (задержка кадра — видимое отставание облаков от горизонта при повороте камеры); **MLS-MPM жидкость** — буфер частиц
  (40 МБ) рисует `FluidEffect` в том же кадре, нужна двойная буферизация состояния; **вода у корпуса** — мала
  (256² × 2 шага). API для них то же — переносить, когда будет двойная буферизация.
* Настройка Settings → Graphics → «Async compute» (Auto / Off; `GameSettings.apply_async_compute`), без поддержки —
  «Auto (unavailable)» и пояснение.
* Профилировщик: F9/F10 — строка «Async compute» (сколько работ ушло на вторую очередь и сколько осталось на
  основной, откаты по причинам, ждал ли кадр вторую очередь) и строка GPU `async:вторая очередь` — время её работы
  (метки самой очереди). Метки разных очередей несравнимы (Vulkan/D3D12 не обещают общей шкалы), поэтому само
  перекрытие — в Nsight Systems / Nsight Graphics / PIX (с `--gpu-markers`: «Async Compute (Mariner E6)», «Ocean
  FFT (async)», «Water particles (async)»). Шаги на второй очереди в строках `gpu:ocean_fft` / `gpu:water_particles`
  больше не видны.

### Проверка на ПК (на сервере GPU нет — проверено только сборкой и тестами без GPU)

1. Собрать (`build_windows.bat`), запустить игру с `--verbose`: в логе `RenderingDevice: async compute queue enabled
   (queue family N, GPU timestamps yes)`. F9 — строка «Async compute: работ ... на второй очереди», `fallbacks` — пусто
   или только `new_uniform_set` / `used_by_main_queue` первых кадров.
2. **Vulkan + слои проверки:** `--rendering-driver vulkan --gpu-validation` (или Vulkan Configurator с
   `VK_LAYER_KHRONOS_validation`, включить *synchronization validation*): ни одной ошибки про очереди
   (`VUID-vkCmdPipelineBarrier-srcStageMask`, `queue family ownership`, `SYNC-HAZARD-*`) за минуту шторма.
3. **D3D12 + debug layer:** `--gpu-validation` (debug layer) и `--gpu-abort`; отдельно GPU-based validation (PIX →
   Settings → *GPU-based validation* или D3D12 debug layer с GBV): нет ошибок `RESOURCE_BARRIER_*`,
   `INVALID_STATE`, `COMMAND_LIST_TYPE`. Проверить оба режима барьеров: с DLL Streamline (старые барьеры) и без них
   (с Agility SDK — enhanced barriers).
4. **Перекрытие:** Nsight Systems (трасса GPU: строки очередей «Compute» и «Graphics») или PIX Timing Capture: блоки
   FFT/брызг на очереди compute идут одновременно с графикой основной; кадр (GPU) короче, чем с Settings → Graphics →
   Async compute = Off (сравнить F10 «GPU вьюпорт» и общий кадр в одинаковой сцене, ~1–2 мс в шторм на RTX 2070).
5. Переключить Auto/Off на лету, сменить размер окна, Ctrl+F4 (RT-отладка) и FSR2/DLSS — без падений и мерцания моря/брызг
   (одна «пропущенная» волна при переключении допустима). Пауза (F5) — море стоит.
6. Если что-то не так: Off в настройках (или `rendering/rendering_device/async_compute = false`) возвращает всё на
   основную очередь; дамп падения — `--debug-shaders` (E2b).

## Трассировка пути и фоторежим (патч E5c)

Задача — «фото» уровня оффлайн-рендера и эталон для настройки растровых воды и неба: на паузе мира трассировщик пути
копит сэмплы, пока камера стоит.

### Что перенесено из форка NVIDIA и что своё

Источник — `NVIDIA-RTX/godot`, ветка `nvidia-pt-dlss` (135dff3): `render_forward_clustered_pt.cpp`,
`scene_raytracing_raygen.glsl`, `raytracing_closest_hit_common_inc.glsl`, `raytracing_lights_inc.glsl`,
`brdf_inc.glsl`, `raytracing_hit_inc.glsl`, свойства `Environment.pathtracing_*`.

* **Перенесено:** свойства окружения `pathtracing_enabled`, `pathtracing_debug_mode` (то же перечисление
  `Environment.PathtracingDebugMode`, 23 значения), `pathtracing_samples_per_pixel`, `pathtracing_max_bounces`,
  `pathtracing_denoiser` (`RenderingServer.PathtracingDenoiser`: NONE / DLSS_RAY_RECONSTRUCTION) и
  `RenderingServer.environment_set_pathtracing()` — с теми же именами и значениями; BRDF (Boksansky «Crash Course in
  BRDF», CC0, `brdf_inc.glsl` без изменений: GGX VNDF + Ламберт, зажим шейдинговой нормали, «спасение» сэмплов под
  горизонтом); путь луча из raygen/closest hit (выбор лепестка по яркости, предел диффузных отражений, эмиссия);
  NEE — выбор источника резервуаром, солнце с угловым размером, точечные и прожекторы с затуханием Godot
  (`raytracing_lights_inc.glsl`, сбор света — `gather_lights`); туман первичного отрезка (`fog_inc.glsl` форка);
  выборки вершин (индексы, uv, цвет, TBN — `raytracing_hit_inc.glsl`); RNG PCG и смещение начала луча (Ray Tracing
  Gems); копия глубины R32F → буфер глубины (`CopyEffects::copy_r32f_to_depth_fb`, вариант `MODE_COPY_DEPTH`
  в `copy_to_fb.glsl`).
* **Своё.** В форке трассировщик — RT-конвейер (raygen + miss + hit-группы на каждый материал, SBT, асинхронная
  компиляция) на своей раскладке TLAS. E5a включил только ray query и свою раскладку экземпляров/материалов, поэтому
  трассировщик здесь — **один вычислительный шейдер** (`shaders/raytracing/pathtracer.glsl`) с inline ray query на
  TLAS E5a; тени — тоже ray query (в форке это вариант `USE_RAY_QUERY_SHADOWS`). Добавлено: накопление по кадрам
  (RGBA32F: сумма излучения и доля попаданий первичных лучей), сброс при смене камеры (без учёта дрожания TAA),
  размера, настроек, сцены (хэш TLAS: экземпляры, матрицы, перестройки BLAS, материалы) и света; предел сэмплов
  (дальше — только композиция готового кадра); срез «светлячков» на непрямом свете; сглаживание случайным сдвигом в
  пикселе; небо: растровое небо рисуется на весь кадр до трассировки, первичные промахи показывают его (полное
  разрешение, облака шейдера неба), остальные лучи берут карту освещения неба (radiance); водная среда (см. ниже);
  отладочные виды без данных DLSS RR показывают альбедо; русская рулетка после 3 отражений.
* **Не перенесено:** компиляция шейдеров материалов (spatial) в hit-группы (`scene_shader_raytracing.*`,
  `raytracing_custom_fragment_inc.glsl`, правки компилятора шейдеров) — материалы берутся из данных E5a:
  StandardMaterial3D точно (альбедо/ORM/нормали/эмиссия с текстурами, alpha scissor), у ShaderMaterial — параметры
  по именам (`albedo`, `roughness`, `metallic`, `emission`, `texture_albedo`, `use_vertex_color`, ...), код шейдера
  на попадании не выполняется. Это ~2,5 тыс. строк, завязанных на RT-конвейер и раскладку форка; для фоторежима
  достаточно параметров (свои материалы судна задают их). **DLSS Ray Reconstruction** не перенесён: он нужен
  трассировке в реальном времени (1–2 spp и временной шумодав), фоторежим копит сэмплы до сходимости; код RR форка
  связан с его G-буферами, `depth_reconstruct`, `motion_vector_decode` и DLSS-проходом (в форке RR работает только
  с режимом масштабирования DLSS). Значение `PT_DENOISER_DLSS_RAY_RECONSTRUCTION` оставлено для совместимости API —
  предупреждение в лог, шумодава нет. Также нет векторов движения из трассировщика (сцена на паузе: буфер скоростей
  чистится, у апскейлера — «только камера»), процедурной геометрии, источников вне кадра (свет берётся из отсечения
  кадра; в форке — ещё коробка вокруг камеры), площадных источников.

### Как устроено (Forward+, `render_forward_clustered.cpp` + `render_pathtracer.cpp`)

1. Вьюпорт трассируется, если у окружения `pathtracing_enabled`, у вьюпорта `raytracing_scene_enabled` (TLAS E5a
   строится в начале кадра), GPU с ray query, MSAA выкл, один вид, внутренняя текстура RGBA16F с storage. Иначе —
   предупреждение один раз и обычный растр.
2. Вместо предпрохода глубины, непрозрачного прохода, прохода движения и позднего непрозрачного прохода (E4):
   очистка (цвет фона, глубина, скорости), небо на весь кадр, затем вычислительный проход: при первом кадре
   накопления — глубина центрального луча, затем `samples_per_pixel` путей на пиксель, сумма в буфер накопления,
   кадр = сумма / N + (1 − доля попаданий) × небо. Глубина копируется в буфер глубины.
3. Дальше всё как обычно: эффекты компоновщика, прозрачный проход (растр со светом и тенями Godot поверх), туман
   объёма, постобработка и тональная кривая. SSAO/SSIL/SSR/SDFGI/VoxelGI/SSS для такого кадра не считаются.
4. Прозрачные поверхности (стёкла, частицы, дождь) в TLAS нет — лучи проходят сквозь, сами они рисуются растром.

**Вода (диэлектрическая среда).** ShaderMaterial с параметром `rt_ior` > 1 становится средой
(`RT_MAT_FLAG_DIELECTRIC` = 64, раскладка 96 Б не меняется — поля переиспользуются): `rt_absorption` и
`rt_scattering` (1/м) → `emission_color` и `uv1_scale.xy, uv1_offset.x`, IOR → `specular`, `roughness` —
шероховатость границы, `albedo` — цвет пены, доля пены — альфа цвета вершин. Такие экземпляры в TLAS не «opaque».
На границе — микрограни GGX, Френель диэлектрика, отражение или преломление (полное внутреннее отражение), блик
солнца (NEE зеркального лепестка). В толще — Бер-Ламберт и однократное рассеяние солнца (с видимостью по одному
теневому лучу из точки отрезка, сквозь поверхность воды) и неба аналитически по отрезку (глубина — от уровня входа
в воду); промах в толще — бесконечная толща. Теневые лучи из воды проходят поверхность с ослаблением, над водой
волна заслоняет солнце. Камера под водой определяется лучом вверх.

**Детали поверхности в пикселе** (2026-10-23, по жалобе «волны сглажены, пены нет»): у среды могут быть параметры
`rt_wave_tex0` / `rt_wave_tex1` (RGBA: наклон x, z двух периодических карт в каждой), `rt_wave_scale` (vec4, 1 /
плитка карты, 0 — выкл), `rt_foam_tex` (R — карта порогов с равномерным распределением) и `rt_foam_scale` (vec2, два
масштаба; вторая выборка повёрнута). Они упаковываются в поля, которые среде не нужны
(`RenderRaytracing::apply_dielectric_detail`: индексы — albedo/normal/orm, масштабы — metallic, ao_strength,
normal_map_depth, emission_strength, масштабы пены — half2 в битах uv1_offset.y; флаги `RT_MAT_FLAG_WAVE_DETAIL` =
128, `RT_MAT_FLAG_FOAM_PATTERN` = 256). Соглашение о сетке: UV — невозмущённая точка x, z в осях объекта (к ней
прибавляется начало экземпляра; экземпляр без поворота), цвет вершины: RG — добавочный наклон (× 2 − 1), B — множитель
наклонов карт, A — покрытие пеной. Нормаль границы — по наклонам всех карт в точке попадания (первичный луч —
B-сплайн бикубически, как вода растра W17; остальные — билинейно, мип 0: фильтрует накопление), нормаль вершины лишь
решает, с какой стороны луч. Пена — где порог выше 1 − покрытие, у края тоньше (плотность = вероятность пены).
Шейдинговая нормаль ≠ треугольник: среда меняется, только если луч действительно прошёл треугольник, отражение
остаётся со своей стороны.

**Объёмный туман** (тот же кадр): текстура объёма тумана растра (`Fog::VolumetricFog::fog_map`) накладывается на
пиксели трассировщика по глубине центрального первичного луча так же, как в непрозрачном проходе (`rgb` — свет
тумана, `a` — пропускание); раньше пиксели трассировщика оставались без дымки и выглядели темнее и контрастнее растра.

### API

| что | |
|---|---|---|
| `Environment.pathtracing_enabled` | вкл (false) |
| `pathtracing_samples_per_pixel` | сэмплов на пиксель за кадр (1, 1–64) |
| `pathtracing_max_bounces` | отражений (3, 1–8; диффузных не больше 2, как в форке) |
| `pathtracing_debug_mode` | `Environment.PathtracingDebugMode`, `RT_DEBUG_*` (0) |
| `pathtracing_denoiser` | `RenderingServer.PT_DENOISER_*` (NONE) — RR зарезервирован |
| `pathtracing_accumulate` | копить по кадрам (true); false — каждый кадр заново |
| `pathtracing_max_samples` | предел накопления (0 — без предела); достигнут — кадр только собирается |
| `pathtracing_firefly_clamp` | предел яркости сэмпла на непрямом свете (0 — выкл) |
| `RenderingServer.environment_set_pathtracing(env, enable, debug_mode, spp, max_bounces, denoiser)` | как в форке |
| `RenderingServer.environment_set_pathtracing_accumulation(env, accumulate, max_samples, firefly_clamp)` | своё |
| `RenderingServer.pathtracing_is_supported()` | Forward+, ray query, `scene_acceleration_structures` |
| `Viewport.get_pathtracing_sample_count()` / `RenderingServer.viewport_get_pathtracing_sample_count(vp)` | сэмплов в кадре (0 — кадр не трассировался) |
| `Viewport.reset_pathtracing()` / `RenderingServer.viewport_reset_pathtracing(vp)` | начать накопление заново (то, что движок не видит: небо, параметры шейдеров) |

Из GDScript на стоковом Godot свойств нет — проверять `ClassDB.class_has_method("Viewport",
"get_pathtracing_sample_count")` и задавать через `env.set("pathtracing_enabled", true)`.

### Фоторежим в игре (F11)

`scripts/photo/photo_mode.gd` (`PhotoMode`): мир на паузе (`Ocean.paused`), свободная камера (WASD + мышь, колесо
— скорость), интерфейс и панель погоды скрыты, клавиши игры не действуют. **P** — трассировка пути (где
`PhotoMode.pt_problem()` пусто: сборка Mariner с E5c, Forward+, Vulkan, ray query, `scene_acceleration_structures`):
`RTSceneControl` включает TLAS (живое море — на слой 20, вне TLAS, и скрыто), `OceanBake` запекает море (см. ниже) на
слой 19 (камера его не видит), автоэкспозиция заморожена на значении растра (`ExposureEffect.hold`), кадр 1:1 без TAA/FXAA/апскейлера/генерации кадров, карта неба 512, выключены GTAO,
свет от моря, подводный вид, RT-отражения и F4-отладка; окружение: 1 spp за кадр, 4 отражения, срез 16, предел —
настройка Graphics → «Photo samples» (256–4096, по умолчанию 1024; **[ / ]** — на лету). На экране — счётчик
«N / цель». Сдвиг камеры начинает накопление заново (движок сам); встала дальше 20 м от центра снимка моря — снимок
заново. Через 12 кадров после включения накопление сбрасывается один раз (карта неба обновляется по кадрам).
**Enter** — снимок в `user://photos/photo_<дата>[_ptN].png` (кадр как на экране) и `.exr` (линейный HDR после
эффектов и экспозиции, до тональной кривой — `PhotoCaptureEffect`, где `Image.save_exr` доступен: в редакторе да, в
экспортированной игре без модуля tinyexr — только PNG). Без поддержки трассировки — тот же снимок растра.
**Esc / F11** — выход: пауза, камера (игрок там, где был), интерфейс, маска камеры, окружение, эффекты, слой моря.

**Море для трассировщика** (`scripts/photo/ocean_bake.gd`, `shaders/photo/ocean_bake.glsl`): смещение FFT есть
только в вершинном шейдере, поэтому вычислительный проход повторяет его (три каскада, огибающая шторма, сжатие
гребней) на сетке 897 × 897 вокруг камеры (0,2 м у центра, рост шага 1,6 % на клетку, край ~15 км), нормали вершин —
по уклонам каскадов, пена — покрытие в альфе цвета вершин (барашки, память FFT, карта пены W21, ближняя сетка, пол
по Бофорту W18, пена у борта по обводу ватерлинии и кильватер); CPU читает буферы (`buffer_get_data`, разово) и
строит ArrayMesh, BLAS строит E5a. Детали пикселя: тот же проход копирует наклоны всех 4 каскадов FFT (с рябью c3
W23) в две RGBA16F-текстуры 256² (`rt_wave_tex0/1`, масштабы 1 / плитка), UV сетки — невозмущённая точка, цвет
вершины RG — наклон ближней сетки, B — огибающая шторма; рисунок пены — карта порогов игры `data/ocean/foam.bin`
(`rt_foam_tex`, масштабы 17 и 6,3 м, как свежая пена растра). Материал `shaders/photo/pt_water.gdshader`: `rt_ior`
1,333, полное ослабление — как у вида воды (`Ocean.water_absorb() + water_scatter()`), доля рассеяния подобрана так,
чтобы глубокая вода при текущем свете была той же яркости, что излучение толщи растра (`OceanBake.body_albedo`:
`body_gain`, цвета deep/glow, свет солнца и неба), шероховатость по шторму, пена — `water_look()["foam"]`. Без FFT —
сетка по `Ocean.get_height` (Герстнер). Не входят: волна-убийца, «кошачьи лапы» ряби (W23), второй рисунок старой
пены (сеть прожилок), пена у предметов по глубине кадра.

**Что не попадает в кадр трассировщика:** эффекты компоновщика игры, считающие свет сами (GTAO, отражённый морем
свет, RT-отражения E5b, подводный вид), выключены — это делает трассировщик; облака — через небо (шейдер неба за
промахами, карта освещения для отражений и света); жидкость MLS-MPM и лучи света работают поверх кадра как обычно,
экспозиция — замороженная на значении растра; объёмный туман — на пикселях трассировщика по первичной глубине (как у
непрозрачных растра) и у прозрачных; частицы, дождь и стёкла — растром поверх.

### Проверка на ПК (на сервере GPU нет — проверено сборкой, doctest и проверкой компиляции шейдера glslang)

1. Сборка с E5c, запуск с `--rendering-driver vulkan` (или драйвер Vulkan в настройках проекта), включить
   `rendering/raytracing/scene_acceleration_structures` (перезапуск). Weather Simulation, F5 не обязателен.
2. **F11** → «Photo mode - P - path traced». **P** → через 1–2 с счётчик «Path traced: N / 1024». В логе нет
   ошибок `Path tracing ...`, `RenderingDevice`, `uniform set`.
3. Камера стоит — шум уходит за ~100–300 сэмплов; двинуть — сброс; Enter — `user://photos/*.png` (+ `.exr` в
   редакторе). Сравнить с растром (P ещё раз).
4. Вода: блик солнца, преломление корпуса под водой, цвет толщи по пресету моря (панель погоды до входа), пена на
   гребнях; камера под водой (опустить ниже поверхности) — толща, поверхность снизу с полным отражением.
   Сравнение с растром (P туда-обратно, камера стоит): яркость кадра та же (экспозиция заморожена), толща воды той же
   яркости, дымка объёмного тумана на месте; вблизи — мелкие волны и рябь без граней сетки, пена рисунком (кучки,
   крошка) на гребнях, у борта и в кильватере; `RT_DEBUG_NORMALS`-подобный вид (`pathtracing_debug_mode` = 3) на
   воде — рябь в нормалях.
5. Отладочные виды: `fx.env.pathtracing_debug_mode = Environment.RT_DEBUG_ALBEDO` (2 — нормали, 20 — глубина) из
   отладчика — альбедо и нормали судна/груза верные.
6. Esc — всё как было (пауза, HUD, RT-отражения, море). Повторить на шторме 10–12 баллов и ночью (огни судна).
7. Если чёрный кадр / потеря устройства: `--gpu-validation`, дамп `--debug-shaders` (E2b); Nsight Graphics — проход
   «Path Tracer (Mariner E5c)».

## Mesh-шейдеры (патч E7)

Задача плана — GPU-отсечение тысяч контейнеров/обломков и плотная сетка моря у камеры. Патч даёт инфраструктуру
(новый тип конвейера в RD, драйвер Vulkan, граф рендера, импорт шейдеров) и отладочный вид в игре; настоящий
GPU-driven рендер сцены — дальше (см. «Что дальше»).

### Что было в апстриме

* В Godot 4.7 / master mesh-шейдеров нет. Открытый PR [godotengine/godot#88934](https://github.com/godotengine/godot/pull/88934)
  («Implement Mesh Shader support for Rendering Device Vulkan and DirectX12», с 4.3, не влит): стадии
  `SHADER_STAGE_MESH_TASK` / `SHADER_STAGE_MESH`, `draw_list_dispatch_mesh*`, `SUPPORTS_MESH_SHADER`, лимиты групп;
  фактически только Vulkan — путь D3D12 не работает: перевод SPIR-V → DXIL отвергает EXT-стадии. Его перенос на 4.7
  в форке 60k41p/godot (PR #7) — так же «D3D12 still fails». Предложение — godot-proposals#11272.
* В форке NVIDIA (`NVIDIA-RTX/godot`, ветки `nvidia-pt-dlss`, `fg-reflex`, `backport-463`) по mesh-шейдерам ничего нет.
* Наш патч свой, по той же схеме, но с именами из плана (`TASK`, `#[task]`, `draw_list_draw_mesh_tasks*` — как
  `vkCmdDrawMeshTasks*EXT`), с непрямыми вызовами со счётчиком/шагом, полной таблицей лимитов, проверками и тестами.
  Если апстрим когда-нибудь вольёт #88934 — имена разойдутся (перечисления дописаны в конец, значения те же 10/11).

### Как устроено

* `RenderingDeviceCommons`: `SHADER_STAGE_TASK` = 10, `SHADER_STAGE_MESH` = 11, `SHADER_STAGE_MAX` = 12 (биты
  1024/2048), имена «Task»/«Mesh»; `SUPPORTS_MESH_SHADER` = 14, `SUPPORTS_MESH_SHADER_INDIRECT_COUNT` = 15; лимиты
  49–70 (`LIMIT_MAX_TASK_WORKGROUP_COUNT_X/Y/Z`, `_TOTAL_COUNT`, `_INVOCATIONS`, `_SIZE_X/Y/Z`,
  `LIMIT_MAX_TASK_PAYLOAD_SIZE`, то же для mesh, `LIMIT_MAX_MESH_OUTPUT_VERTICES/PRIMITIVES`,
  `LIMIT_MAX_MESH_SHARED_MEMORY_SIZE`, предпочтительные размеры групп) — без поддержки 0. Всё дописано в конец.
* Шейдеры: glslang `EShLangTask` / `EShLangMesh` (`GL_EXT_mesh_shader`, SPIR-V 1.4); `.glsl`-файлы с секциями
  `#[task]` / `#[mesh]` / `#[fragment]` импортируются как `RDShaderFile` (task без mesh, mesh вместе с vertex или
  тесселяцией — ошибка файла); отражение контейнера — конвейер растеризации, стадии push-констант и uniform; та же
  проверка сочетания стадий (`RenderingDeviceCommons::validate_mesh_shader_stages`). Кнопки стадий в редакторе
  шейдерных файлов. Заодно исправлены имена стадий в `RDShaderFile::print_errors` (было 5 из 10).
* Конвейер: `render_pipeline_create` с шейдером, где есть mesh-стадия, — без вершинного формата
  (`INVALID_FORMAT_ID`); `draw_list_draw()` / `_indirect()` с таким конвейером — ошибка (и наоборот).
* Рисование: `draw_list_draw_mesh_tasks(dl, x, y = 1, z = 1)` — группы первой стадии (task, или mesh без task);
  `draw_list_draw_mesh_tasks_indirect(dl, buffer, offset = 0, draw_count = 1, stride = 0)` — записи по 12 байт
  (x, y, z; `stride` 0 = 12); `draw_list_draw_mesh_tasks_indirect_count(dl, buffer, offset, count_buffer,
  count_offset, max_draw_count, stride = 0)` — число вызовов из буфера GPU. Проверки: поддержка, конвейер с mesh,
  лимиты групп, push-константы, наборы uniform, флаг `STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT`, выравнивание и границы.
* Граф рендера: инструкции `TYPE_DRAW_MESH_TASKS*` (дописаны); непрямые буферы и буфер счётчика — использование
  `INDIRECT_BUFFER_READ` (барьер после записи compute-шейдером в том же кадре ставится сам); наборы uniform — со
  стадиями `PIPELINE_STAGE_TASK/MESH_SHADER_BIT` (= значения Vulkan 1<<19, 1<<20). Для второй очереди (E6) они —
  графические стадии → `ALL_COMMANDS`.
* Vulkan: на устройствах Vulkan 1.2+ запрашиваются `VK_EXT_mesh_shader` и `VK_KHR_draw_indirect_count`; включаются
  только `taskShader` + `meshShader` (без multiview, shading rate примитивов и запросов статистики); свойства →
  лимиты; `vkCmdDrawMeshTasks*EXT` через `vkGetDeviceProcAddr`; таблицы стадий, барьеры, подгруппы. Без функций —
  предупреждение и «не поддерживается».
* `has_feature()` / `limit_get()` безопасны на неинициализированном `RenderingDevice` (false / 0).

### D3D12

Сначала (E7) на D3D12 mesh-шейдеров не было: Mesa, которой драйвер переводит SPIR-V в DXIL, не знает стадий
mesh/amplification. С патча E7b `0076` они есть — стадии mesh-конвейеров идут другим путём (SPIRV-Cross → HLSL →
DXC), подробности — в разделе «Mesh-шейдеры на D3D12».

### API (GDScript)

На стоковом Godot констант и методов нет — проверять `ClassDB.class_has_method("RenderingDevice",
"draw_list_draw_mesh_tasks")`, константы брать через `ClassDB.class_get_integer_constant`, вызывать через `call()`
(так делает `scripts/render/meshlet_debug_effect.gd`).

```gdscript
var rd := RenderingServer.get_rendering_device()
if rd.has_feature(RenderingDevice.SUPPORTS_MESH_SHADER):
	var src := RDShaderSource.new()
	src.source_task = task_glsl            # #version 450 + #extension GL_EXT_mesh_shader : require
	src.source_mesh = mesh_glsl
	src.source_fragment = frag_glsl
	var spirv := rd.shader_compile_spirv_from_source(src)   # или load("res://x.glsl") с #[task] / #[mesh]
	var sh := rd.shader_create_from_spirv(spirv)
	var pipe := rd.render_pipeline_create(sh, rd.framebuffer_get_format(fb), RenderingDevice.INVALID_FORMAT_ID,
		RenderingDevice.RENDER_PRIMITIVE_TRIANGLES, raster, ms, depth, blend)
	var dl := rd.draw_list_begin(fb)
	rd.draw_list_bind_render_pipeline(dl, pipe)
	rd.draw_list_bind_uniform_set(dl, us, 0)
	rd.draw_list_draw_mesh_tasks(dl, groups)                 # или _indirect(dl, args_buf) / _indirect_count(...)
	rd.draw_list_end()
	rd.limit_get(RenderingDevice.LIMIT_MAX_MESH_OUTPUT_VERTICES)   # >= 256 на любом GPU с поддержкой
```

Буферы для `_indirect*` — `storage_buffer_create(..., usage = STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT)`, записи
`uint x, y, z` (12 байт). `_indirect_count` — при `SUPPORTS_MESH_SHADER_INDIRECT_COUNT`.

### Игра: отладочный вид Shift+F4

Почему не настоящий рендер контейнеров: эффект компоновщика рисует сырыми `draw_list` в цвет и глубину кадра
(`FramebufferCacheRD` из `get_color_layer` + `get_depth_layer`), но без системы материалов Godot — без теней,
тумана, GI, векторов движения, отражений. Заменить им MultiMesh сорванных контейнеров (их до 2048, это и так один
вызов отрисовки) — хуже картинка, а сетку моря у камеры пришлось бы переписать вместе со всем шейдером воды.
Поэтому в игре — отладочный вид, который проверяет весь путь E7 на настоящих данных:

* `scripts/render/meshlet_debug_effect.gd` (`MeshletDebugEffect`, после непрозрачного прохода) +
  `shaders/meshlet/meshlet_containers.glsl.txt`. Расширение не `.glsl` нарочно: стоковый Godot при импорте
  `.glsl` с `#[task]` / `#[mesh]` выдал бы ошибку; файл читается `FileAccess`, делится на секции
  (`#[common]` + `#[task]` / `#[mesh]` / `#[fragment]`) и компилируется через `RDShaderSource` только на сборке E7.
  При экспорте игры добавить `*.glsl.txt` в фильтр «не-ресурсных» файлов.
* **task** (32 потока — 32 экземпляра): 8 углов коробки → отсечение пирамидой видимости (текущий кадр) → Hi-Z
  прошлого кадра (`HiZEffect`, обратный Z) с матрицей прошлого кадра → грани, обращённые к камере → мешлеты в
  payload → `EmitMeshTasksEXT`. **mesh** (128 потоков — мешлет): участок грани 16×4 квада (85 вершин, 128
  треугольников) с гофрой контейнера; 18 мешлетов на коробку. **fragment**: Ламберт + окружение, цвет мешлета.
* Shift+F4: выкл → сорванные контейнеры (упрощённые, `LostCargo.meshlet_view` — их MultiMesh на это время пуст) в
  цветах мешлетов → + 16384 синтетических обломков вокруг судна (нагрузочный тест: всё генерируется в шейдере из
  номера) → выкл. Раз в 2 с — счётчики GPU: экземпляров, в кадре, после Hi-Z, мешлетов, треугольников. Без
  поддержки — причина (не сборка E7 / нет RenderingDevice / D3D12 / нет `VK_EXT_mesh_shader`).

### Что дальше (GPU-driven, по плану)

1. Свой проход сцены с материалом (вторая часть E4 — рисование своей геометрии в цели кадра): mesh-шейдерные контейнеры/обломки, пишущие G-буфер Forward+ (нормали,
   шероховатость, векторы движения) — тогда освещение и туман движка заработают и для них; тени — тем же
   конвейером в карту теней.
2. Мешлеты из настоящих мешей (meshoptimizer есть в движке: `meshopt_buildMeshlets` при импорте), кластерное
   отсечение конусом нормалей, LOD по ошибке экрана.
3. Компактный список видимых экземпляров compute-шейдером → `draw_list_draw_mesh_tasks_indirect_count` (один вызов
   на все типы обломков), двухфазное отсечение Hi-Z (прошлый кадр + проверка новых видимых).
4. Сетка моря у камеры в mesh-шейдере — только вместе с переносом шейдера воды в свой проход.

### Проверка на ПК (на сервере GPU нет — проверено сборкой, doctest и компиляцией шейдеров glslang)

1. Сборка с E7, запуск с `--rendering-driver vulkan`. В логе с `--verbose`: `- Vulkan Mesh Shader supported
   (VK_EXT_mesh_shader)` и лимиты (у RTX: 256 вершин / 256 примитивов). На D3D12 Shift+F4 пишет «Mesh-шейдеры
   недоступны: нужен Vulkan …» — так и должно быть.
2. Сорвать контейнеры: шторм 10+ баллов при ослабленных найтовах (J — план груза, 3 — без найтовки) или волна-убийца
   (K), либо загрузить сохранение с сорванным грузом (без них Shift+F4 покажет только поле обломков на шаге 4).
   **Shift+F4** → «lost containers (meshlet colours)»: контейнеры на месте MultiMesh, пёстрые участки граней, гофра
   на бортах. Через 2 с — счётчики; «в кадре» меньше «экземпляров», если часть за спиной.
3. Повернуться спиной к контейнерам — «в кадре» → 0; спрятать их за судном/надстройкой — падает «после Hi-Z».
4. **Shift+F4** ещё раз — +16384 обломков: в счётчике ~16 тыс. экземпляров, в кадре — доля, после Hi-Z — меньше
   (за корпусом судна), треугольников — сотни тысяч, а не ~37 млн (16384 × 18 × 128). FPS в профиле F9.
5. Слои проверки Vulkan (`VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation` или `--gpu-validation`): без ошибок
   `VUID-vkCmdDrawMeshTasks*`, `VUID-VkGraphicsPipelineCreateInfo*`, синхронизации буфера счётчиков.
6. Nsight Graphics / RenderDoc: в кадре `vkCmdDrawMeshTasksEXT` с ~ (N/32) группами task; в Nsight — стадии
   Task/Mesh. Shift+F4 до «выкл» — MultiMesh контейнеров вернулся.
7. Проверка API без игры: `RenderingDevice.has_feature(SUPPORTS_MESH_SHADER)` и `limit_get(LIMIT_MAX_MESH_*)` в
   консоли отладчика; `.glsl` с `#[task]` / `#[mesh]` импортируется в редакторе сборки E7 без ошибок.

## Вторая видеокарта (патч E8)

Задача — шаг MG1e плана MG (`docs/perf_plan.md`): считать фоновые compute-задачи на второй видеокарте (обычно
встроенной в процессор рядом с дискретной). В Godot 4.7 `create_local_rendering_device()` создаёт устройство на той
же карте, что и основное (повторный автовыбор по типу), выбрать другую нельзя, а списка устройств в API нет (только
`--gpu-index` для всего процесса). В апстриме и форке NVIDIA этого нет — патч свой.

### API

| что | |
|---|---|---|
| `RenderingServer.get_physical_devices() -> Array[Dictionary]` | устройства активного драйвера, по порядку его списка (индексы те же, что у `--gpu-index`); без `RenderingDevice` (Compatibility, headless) — пусто |
| `RenderingServer.create_local_rendering_device_on(device_index) -> RenderingDevice` | локальное устройство на физическом устройстве `device_index`; неверный индекс / нет `RenderingDevice` / драйвер не создал — `null` и ошибка в лог. Тот же индекс, что у основного, допустим (обычное локальное устройство на той же карте) |

Ключи словаря: `index`, `name`, `vendor_id`, `vendor_name`, `device_id` (PCI), `type` (`RenderingDevice.DeviceType`:
0 другое, 1 встроенная, 2 дискретная, 3 виртуальная, 4 программная), `type_name`, `dedicated_memory` (байты:
Vulkan — сумма device-local куч, у встроенной это часть ОЗУ; D3D12 — `DedicatedVideoMemory`), `shared_memory` (Vulkan —
остальные кучи, D3D12 — `SharedSystemMemory`), `uma` (память общая с ЦП: встроенная или программная — читать
результат дёшево), `is_main` (на нём основное устройство игры), `api` (`Vulkan` / `D3D12` / `Metal`), `api_version`
(Vulkan — версия устройства; D3D12 — пусто).

Локальное устройство — как обычное из `create_local_rendering_device()`: принадлежит потоку, который его создал;
`submit()` / `sync()`, `buffer_get_data()` / `texture_get_data()`, `buffer_get_data_async()`; освобождать `free()` на том
же потоке. Его `get_device_name()` / `get_device_type()` / `has_feature()` / `limit_get()` — про своё устройство
(возможности и расширения E5a/E7 — ray query, mesh-шейдеры — запрашиваются у каждого устройства отдельно и
включаются, только если есть). Вторая очередь E6 у локальных устройств не создаётся. Если на устройстве нет
семейства очередей с графикой, берётся compute-очередь (draw list тогда недоступны).

Обмен с основной картой — через ОЗУ: `buffer_get_data()` на второй → `buffer_update()` / `texture_update()` на основной
(отдельных помощников нет). На встроенной (`uma`) чтение — копия из той же ОЗУ; запись в дискретную идёт по шине на
следующий кадр. Результаты держать маленькими (поля погоды, спектры, сетки — сотни КБ, не кадры 1080p).

```gdscript
# рабочий поток (WorkerThreadPool), не главный
var devices: Array = RenderingServer.call("get_physical_devices")   # на стоковом Godot метода нет - ClassDB/call
var rd: RenderingDevice = RenderingServer.call("create_local_rendering_device_on", 1)
# ... shader_create_from_spirv / storage_buffer_create / compute_list_* ...
rd.submit(); rd.sync()
var bytes := rd.buffer_get_data(buf)
rd.free()
```

### Как устроено

* `RenderingContextDriver::device_get_info()` — память, PCI-идентификатор, UMA, уточнённый тип (Vulkan:
  `vkGetPhysicalDeviceMemoryProperties`, `deviceID`, `apiVersion`; D3D12: `DXGI_ADAPTER_DESC1` и при первом запросе
  `D3D12_FEATURE_ARCHITECTURE.UMA` — для этого на адаптере создаётся устройство D3D12, у адаптера оно одно на
  процесс, так что для занятого адаптера это то же устройство). На D3D12 Godot считает «дискретной» любую карту с
  `DedicatedVideoMemory > 0`, а встроенные Intel сообщают 128 МБ — в списке E8 такая карта с UMA — «встроенная»
  (автовыбор основной карты Godot не меняется).
* `RenderingDevice::initialize(context, window, device_index)` — при `device_index >= 0` автовыбор пропускается;
  `create_local_device_on()` проверяет индекс до создания. Драйвер узнаёт, что устройство локальное
  (`RenderingDeviceDriver::set_local_device`): для локальных **не** вызываются Streamline (регистрация
  устройства/адаптера, маркеры, прокси `D3D12CreateDevice`), Aftermath (расширения NV диагностики, `DX12_Initialize`
  — на не-NVIDIA он падал бы с ошибкой), а для явно выбранного устройства — и хуки XR (адаптер/устройство/очередь
  OpenXR). Раньше локальные устройства на D3D12 с Streamline и Aftermath это всё проходили — тоже исправлено.
* **Vulkan + Streamline.** С DLL Streamline volk загружает Vulkan через `sl.interposer.dll`. Его `vkCreateDevice`
  рассчитан на одно устройство: заново инициализирует плагины DLSS/Reflex для нового устройства, а обёртки
  `vkCmdBindPipeline`, `vkCmdPipelineBarrier`, `vkCmdBindDescriptorSets`, `vkBeginCommandBuffer`, `vkCreateImage`,
  `vkDeviceWaitIdle`, `vkDestroyDevice` и функций swap chain зовут таблицу **последнего созданного** устройства (проверено
  по исходникам Streamline 2.10.0, `sl.interposer/vulkan/wrapper.cpp`). Второе устройство на Intel сломало бы и его, и
  DLSS на основном (вызовы драйвера NVIDIA с объектами Intel). Поэтому при работе через интерпозер E8 заменяет в volk
  эти функции и `vkGetDeviceProcAddr` прокладками: по ключу диспетчеризации объекта (первое слово `VkDevice` /
  `VkQueue` / `VkCommandBuffer` — общий указатель таблицы загрузчика, как в слоях Vulkan) вызовы локальных устройств
  идут прямо в загрузчик Vulkan (`vulkan-1.dll`, загружен volk рядом с интерпозером), основного — в интерпозер, как
  раньше. `vkCreateDevice` локального устройства — тоже мимо интерпозера. В лог (`--verbose`): `Vulkan: interposer in
  use (N device functions wrapped); local rendering devices go to the Vulkan loader directly.` Тест — фальшивый
  интерпозер того же устройства (обёртки считают вызовы «чужих» устройств) на lavapipe.
* D3D12 + Streamline: прокси DXGI отдаёт настоящие адаптеры, прокси `D3D12CreateDevice` выдаётся только до
  регистрации основного устройства — локальные устройства создаются системным `D3D12CreateDevice` (или фабрикой
  Agility SDK, если она есть). Ничего обходить не нужно.
* Metal: устройство одно (`device_get_count() == 1`), список из одного элемента без памяти/UMA; создание на индексе 0 —
  обычное локальное устройство. На macOS не собиралось и не проверялось.

### Игра (MG0, заготовка)

`scripts/render/compute_devices.gd` (`ComputeDevices`, на стоковом Godot — через `ClassDB` / `call()`):
`list_devices()`, `pick_secondary()` (не основная, не та же карта под другим драйвером, не программная;
встроенная, затем дискретная), `secondary_problem()` (пусто или почему нет), `create_secondary(info)`,
`run_smoke()` / `run_smoke_async(done)` — проверочная задача `v = v * 3 + 7` на 1 млн чисел (4 МБ) на второй карте с
проверкой на ЦП и временем (создание устройства, расчёт, чтение). **F9** — строка «Вторая видеокарта: #N имя (тип,
память, общая с ЦП)» или «нет — причина» и список устройств; **Shift+F9** — проверочная задача (рабочий поток),
результат в той же строке и в лог; с `--verbose` — то же в лог при запуске. Настройки нет (MG-bench — позже).

### Проверка на ПК (на сервере GPU нет — проверено сборкой, doctest на lavapipe и тестами игры)

1. Тесты движка: `build_windows.bat tests` — среди них `[Mariner][E8]` создают устройство Vulkan на **каждой** карте
   ПК и считают на нём (в `tests.log` строки `Vulkan device #N: ...`); пропустить — `set GODOT_MARINER_TEST_NO_VULKAN=1`.
2. Игра с `--verbose` (D3D12 по умолчанию): в логе `Вторая видеокарта: #1 Intel(R) UHD Graphics ... (встроенная, ...,
   память общая с ЦП)` и `устройства D3D12: #0 NVIDIA ... основная; #1 Intel ...`, затем `RenderingDevice: local device
   on physical device #1: Intel ...` и `Вторая видеокарта: проверочная задача на ...: OK, N мс (...)`. Ожидание для
   UHD 630/770: расчёт 1–5 мс, чтение ~1 мс, создание устройства 50–300 мс (компиляция шейдера — в нём).
3. То же с `--rendering-driver vulkan` и DLL Streamline рядом с exe: в логе ещё `Vulkan: interposer in use (… device
   functions wrapped)` и `Vulkan: local device created past the interposer (Streamline)`; **DLSS (и DLSS-G, Reflex)
   на основной карте работают как раньше** после Shift+F9 (несколько раз подряд) — главное, что проверяем. Без
   DLL строк про интерпозер нет.
4. Одна видеокарта (встроенная выключена в BIOS или её нет): F9 — «Вторая видеокарта: нет - одна видеокарта (NVIDIA
   ...)»; Shift+F9 — «ошибка - одна видеокарта», без ошибок движка. На Vulkan в списке может быть та же карта
   второй раз (Dozen / слой поверх D3D12) — её игра не берёт.
5. Слои проверки: `--rendering-driver vulkan --gpu-validation` + Shift+F9 — без ошибок `VUID-*` для устройства
   Intel; D3D12 `--gpu-validation` — без ошибок debug layer.
6. Если интерпозер Streamline всё же сломался (падение на Shift+F9 только на Vulkan с DLL): лог с `--verbose` и
   F9-строку прислать; обход — убрать DLL Streamline или D3D12.

## Исправления движка (патч E9, `0014`)

Две ошибки Godot 4.7.2, найденные в Terra (лес и трава на GPU, `docs/veg_perf_plan.md` в проекте Terra: VP4, VP9). В
апстриме не исправлены на 4.7.2.

### Буфер команд indirect MultiMesh

`MeshStorage::_multimesh_allocate_data()` (RD) обнулял `command_buffer` без `free_rid`: буфер команд **утекал** при
каждом переразмещении (`multimesh_allocate_data` с другим числом экземпляров — Terra так растит ёмкость групп × 1.4) и
при освобождении MultiMesh, а indirect MultiMesh после переразмещения оставался **без буфера команд**, пока сетку не
зададут заново (`multimesh_get_command_buffer_rd_rid()` — пустой RID, рисования нет). Смена только флага indirect при
том же числе экземпляров игнорировалась.

Теперь буфер команд (по команде на поверхность: число вершин/индексов, число экземпляров, 0, 0, 0) пересоздаётся при
задании сетки и после переразмещения; число экземпляров в нём — `visible_instances`, если задано, иначе 0 (его пишет
compute игры, как и раньше). Освобождается при освобождении MultiMesh и при выключении indirect. RID буфера после
переразмещения **новый** — брать его заново (`multimesh_get_command_buffer_rd_rid`) после каждого
`multimesh_allocate_data`.

Скрипты, написанные под сток, освобождают буфер сами перед `free_rid` MultiMesh (Terra: `_gpu_free_group`) — с патчем
ошибок нет: движок освобождает буфер, только если тот ещё жив (`RenderingDevice::buffer_is_valid()`, новый метод, только
C++; RID не переиспользуются). Обход в Terra можно оставить (нужен на стоке) или убрать для сборки Mariner.

### Лямбда в асинхронном чтении при выходе

Ответы `buffer_get_data_async()` / `texture_get_data_async()` ждут в `RenderingDevice` конца кадра GPU. При выходе это
`RenderingDevice::finalize()` — уже **после** `ScriptServer::finish_languages()`: ответ-лямбда GDScript, разрушенная
или вызванная тогда, портила кучу («corrupted size vs. prev_size», «free(): invalid pointer», код 134). Ответ-метод
был безопасен (вызов проверяет объект). Теперь `Main::cleanup()` до завершения языков на потоке рендера зовёт
`RenderingDevice::discard_pending_data_callbacks()`: копии завершаются, ответы не вызываются. Заодно ответ, чей объект
уже удалён, пропускается молча (раньше — ошибка «Attempt to call … on a freed instance»). Правило игры «в асинхронном
чтении только методы» с патчем не обязательно, но на стоковом Godot остаётся.

### Проверка

* doctest `[Mariner][fixes]` (`tests/mariner/test_mariner_fixes.cpp`, на любом драйвере Vulkan — на сервере lavapipe):
  ответ приходит; отброшенные не вызываются, устройство работает дальше; ответ удалённому объекту пропускается;
  `buffer_is_valid()` (свой, чужого устройства, после освобождения).
* Сквозная проверка (`mariner/tests/fixes_e2e/`, нужен Vulkan; на сервере — xvfb + lavapipe):

  ```
  godot --path mariner/tests/fixes_e2e --rendering-driver vulkan -s lambda_exit.gd     # выход 0, без «corrupted»
  godot --path mariner/tests/fixes_e2e --rendering-driver vulkan -s multimesh_leak.gd  # «mm_check ok», без «StorageBuffer were leaked»
  ```

  `multimesh_leak.gd`: 200 раз — indirect MultiMesh, сетка, переразмещение (буфер команд жив, число вершин 36 у
  BoxMesh), `visible_instances` в буфере, выключение indirect (буфера нет), обход стока (скрипт сам освобождает буфер
  через раз), освобождение. Проверено на сервере (xvfb + lavapipe) сборкой без исправлений и с ними: до — `lambda_exit` падал 3 из 3 (код 134,
  «double free or corruption» / «corrupted double-linked list»), `multimesh_leak` — «mm_check FAIL: after reallocation:
  []…» и «200 RIDs of type "StorageBuffer" were leaked»; после — выход 0 три раза из трёх, «mm_check ok», утечек нет.

### Проверка на ПК

1. `build_windows.bat tests` — в `tests.log` проходят `[Mariner][fixes]` (2 теста на Vulkan).
2. Две команды выше с `mariner\bin\godot.windows.editor.x86_64.console.exe` — на D3D12 (`--rendering-driver d3d12`) и
   Vulkan: «mm_check ok», в конце нет «RIDs of type "StorageBuffer" were leaked», `lambda_exit` выходит с кодом 0.
3. Terra: стенд с лесом и Hi-Z (VP9) — выход без падения (и с ответом-лямбдой, если вернуть её для проверки); F3 —
   трава и деревья рисуются после роста ёмкости групп.

## Кэш теней солнца (патч E10, `0015`)

Направленная тень (солнце, луна) в Godot перерисовывает все каскады каждый кадр: остров, порт, постройки, лес — в
каждом из 4 каскадов. Патч держит **статику** каждого каскада во второй текстуре глубины и каждый кадр копирует её в
атлас теней, а рисует только **динамику** (движущееся, анимированное). Идея — кэш каскадов CryEngine / X-Ray DG,
реализация своя, под Forward+ Godot. По умолчанию **выключен** (поведение стока).

### Как устроено

* **Что статика** (`RendererSceneCull`). У экземпляра запоминается кадр последнего изменения (`version`: перенос,
  смена сетки, AABB). Режим `GeometryInstance3D.shadow_cache_mode`:
  * **Auto** (по умолчанию) — статика, если не менялся `cache_static_after_frames` кадров (30) и сам не меняет свою
    глубину: скиннинг / blend shapes, `TIME` в вершинном шейдере (или во фрагментном с `discard`), indirect
    MultiMesh (данные пишет GPU), частицы — всегда динамика;
  * **Static** — всегда в кэше (например, лес с ветром вдали, где качание тени не нужно);
  * **Dynamic** — всегда каждый кадр.
* **Каскады на сетке.** Чтобы одна и та же статика давала одну и ту же глубину: радиус каскада квантуется (шаг 1/256
  от степени двойки, с гистерезисом — дрожание float при повороте камеры его не меняет), ближняя плоскость по свету
  — на той же сетке 4 текселя, что и x / y в стоке, глубина и размер — постоянные. Направление тени следует за светом
  только при повороте больше `cache_light_angle_threshold` (0,1°): медленное солнце (время суток) не сбрасывает кэш
  каждый кадр, тень отстаёт от солнца не больше чем на порог.
* **Отрисовка** (`RenderForwardClustered`). На каскад — запись кэша (проекция, ориентация, прямоугольник атласа,
  хеш набора статики, поколение текстуры). Совпало — **попадание**: копия прямоугольника из кэша в атлас + динамика
  поверх. Не совпало — **обновление**: статика рисуется в кэш, затем то же. Хеш набора не зависит от порядка
  (отбор многопоточный) и меняется, если статика вошла / вышла из каскада или изменилась.
* **Цена:** вторая текстура размера атласа направленных теней (4096², 32 бит — 64 МБ, 16 бит — 32 МБ) и копия
  прямоугольников каскадов каждый кадр (на GPU — доли мс).
* Ближний каскад сдвигается почти каждый кадр при движении камеры (шаг сетки — 4 текселя, сантиметры) и обновляется;
  дальние (шаг — десятки см … метры) попадают. На судне в открытом море статики рядом нет — выигрыш там даст E10b
  (своя карта тени судна); у острова, в порту, над лесом — этот патч.

### API

| что | |
|---|---|---|
| `rendering/lights_and_shadows/directional_shadow/cache` | вкл. кэш (по умолчанию `false`) |
| `.../cache_static_after_frames` | через сколько кадров без изменений экземпляр Auto — статика (30) |
| `.../cache_light_angle_threshold` | порог поворота света, градусы (0,1) |
| `RenderingServer.directional_shadow_cache_set_enabled(bool)` | вкл./выкл. на лету (со следующего кадра) |
| `RenderingServer.directional_shadow_cache_get_stats() -> Dictionary` | за последний кадр: `cascades`, `hits`, `refreshes`, `uncached`, `static_instances`, `dynamic_instances`, `memory` (байт); `total_hits`, `total_refreshes` — с момента включения |
| `GeometryInstance3D.shadow_cache_mode` / `RenderingServer.instance_geometry_set_shadow_cache_mode()` | Auto / Static / Dynamic |

```gdscript
if ClassDB.class_has_method("RenderingServer", "directional_shadow_cache_set_enabled"):
	RenderingServer.call("directional_shadow_cache_set_enabled", true)
	var s: Dictionary = RenderingServer.call("directional_shadow_cache_get_stats")  # F9: hits/refreshes
```

Только Forward+; Mobile и Compatibility рисуют как раньше. Кэш общий на все вьюпорты: если одно солнце рисуется в
нескольких вьюпортах с разными камерами, каскады будут обновляться каждый раз (как без кэша, плюс копия).

### Проверка

* doctest `[Mariner][E10]`: API и перечисление, свойство узла, настройки, сетка радиуса (не меньше, не больше 1/128,
  устойчивость к дрожанию и на линии сетки), хеш набора (порядок не важен, версии и состав — важны).
* Сквозная (`mariner/tests/e10/shadow_cache.gd`, Vulkan; на сервере xvfb + lavapipe): 400 колонн по 2 тыс.
  треугольников, солнце 4 каскада, шар-динамика, камера. Проверяет: без кэша и с кэшем — та же картинка (разница
  0,0002 из 1 — субпиксельная от сетки каскадов), два кадра из кэша — побитово одинаковы, в покое 4 попадания из 4 и
  0 вызовов отрисовки теней (было 30), движущийся шар — тень та же, что без кэша, кэш попадает; сдвинутая колонна —
  обновление, потом снова попадания и та же картинка; камера на 5 см — ближние каскады обновляются, дальние попадают;
  на 20 м — обновления; солнце на 0,05° — без обновления, на 0,25° — обновление; режим Dynamic; выключение.
  Кадр на lavapipe (ЦП): 244 → 169 мс (−31 %) — на видеокарте выигрыш — время теней статики.

  ```
  godot --path mariner/tests/e10 --rendering-driver vulkan -s shadow_cache.gd   # «sc_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E10]`.
2. `mariner/tests/e10/shadow_cache.gd` на D3D12 (`--rendering-driver d3d12`) и Vulkan — «sc_check ok», строка
   `sc_time` (мс на кадр без кэша / с кэшем).
3. Игра: в `project.godot` `rendering/lights_and_shadows/directional_shadow/cache=true` (или вызов выше); у острова и
   в порту — F9 (нужна строка: `directional_shadow_cache_get_stats`), тени без изменений на глаз, без мерцания и
   «прыжков» при повороте камеры; время суток идёт — тень поворачивается шагами по 0,1° (незаметно); замер теней
   (F10) — с кэшем и без.

## Своя карта тени судна (патч E10b, `0016`)

Своё судно — самый крупный и всегда движущийся объект в кадре. В стоке оно рисуется во все 4 каскада солнца каждый
кадр, а на дальних каскадах его тени грубые (тексели десятки сантиметров) или пропадают вовсе за
`directional_shadow_max_distance`. Патч даёт **тень объекта** (per-object shadow, идея CryEngine; реализация своя):
экземпляры выбранных слоёв рисуют тень в отдельную карту вдоль солнца, подогнанную к их рамке каждый кадр, а из
каскадов (начиная с выбранного) убираются.

### Как устроено

* `DirectionalLight3D.object_shadow_layers` — слои рендера «судна» (0 — выкл.); `object_shadow_size` — размер карты
  (2048 по умолчанию; 150 м судна при 4096 — тексель ~4 см на любом расстоянии); `object_shadow_from_cascade` — с
  какого каскада судно не рисуется (1: в ближнем каскаде остаётся — там тексели мельче; 0 — ни в одном).
* Отбор (`RendererSceneCull`): экземпляры этих слоёв (с учётом `shadow_caster_mask`) собираются в список тени объекта
  вместе с рамкой (в любом потоке, слияние); из каскадов `>= from_cascade` они не попадают. Карта — ортографическая в
  том же базисе света, что и каскады (с E10 — тот же порог поворота солнца), по рамке с запасом в тексель; глубина —
  от верха судна до низа и ещё на высоту судна (не меньше 50 м) дальше по свету (море под судном); приёмники дальше —
  как на дальней плоскости (в тени).
* Отрисовка (Forward+): своя текстура глубины (формат атласа направленных теней), проход 4 той же партии теней;
  в шейдере сцены — `тень = min(тень каскадов, тень объекта)` внутри карты (PCF, смещение и нормальное смещение
  света). Тень объекта не гаснет на `directional_shadow_max_distance` — судно с тенью видно издалека.
* С кэшем E10: судно больше не в каскадах 1–3 — они попадают в кэш, пока судно идёт (проверено: 39 попаданий из 40).
* Только Forward+; на Mobile / Compatibility судно остаётся в каскадах, как в стоке. Объёмный туман берёт тень из
  каскадов — лучи в тумане от судна только в ближнем каскаде (при `from_cascade = 1`).

### API

```gdscript
var sun: DirectionalLight3D = ...
if "object_shadow_layers" in sun:                       # сборка Mariner
	sun.object_shadow_layers = 1 << (SHIP_LAYER - 1)    # слои корпуса, надстройки, помещений судна
	sun.object_shadow_size = 4096
	sun.object_shadow_from_cascade = 1
```

`RenderingServer.light_directional_set_object_shadow(light, layers, size, from_cascade)` — то же.

### Проверка

* doctest `[Mariner][E10b]`: свойства, значения по умолчанию, ограничения сеттеров, метод RenderingServer.
* Сквозная (`mariner/tests/e10/object_shadow.gd`, lavapipe): «судно» (корпус и 40 блоков надстройки на слое 2) над
  землёй, солнце 4 каскада. Тень только из карты объекта (`from_cascade = 0`) совпадает с тенью каскадов (разница
  0,0001 против 0,0026 у «без тени судна»); с `from_cascade = 1` примитивов в тенях 1796 → 812; за
  `max_distance` 20 м каскады тень судна теряют, тень объекта — остаётся; судно сдвинулось — тень следом; с кэшем E10
  каскады попадают, пока судно идёт.

  ```
  godot --path mariner/tests/e10 --rendering-driver vulkan -s object_shadow.gd   # «os_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E10b]`.
2. `object_shadow.gd` на D3D12 и Vulkan — «os_check ok».
3. Игра: судну — свой слой рендера (или несколько: корпус, надстройка, помещения), солнцу —
   `object_shadow_layers` с ними и `object_shadow_size = 4096`; смотреть: тени надстройки на палубе с кормы и с носа
   (раньше — дальние каскады), тень судна на воде издалека (дрон, F1), с мостика — без изменений (ближний каскад),
   нет «полос» на краях карты, нет мерцания тени на качке; F10 — время теней с ней и без (и с кэшем E10).

## Контактные тени (патч E11, `0017`)

Карта тени солнца — тексели от сантиметров (ближний каскад) до десятков сантиметров: под ящиком на палубе, у
основания кнехта, под тросом, у кромки комингса тень «отрывается» от предмета или пропадает. Патч добавляет
**экранные контактные тени** солнца (идея — X-Ray DG, CryEngine, Days Gone; реализация своя под Forward+): после
предпрохода глубины compute-проход для каждого пикселя ведёт короткий луч к солнцу в пространстве вида и проверяет по
буферу глубины, не прошёл ли луч за видимой поверхностью.

### Как устроено

* `DirectionalLight3D.contact_shadow_length` — длина луча, м (0 — выкл.); работает у света с тенями, берётся первый
  такой направленный свет. Настройки проекта `rendering/lights_and_shadows/contact_shadows/`: `steps` (16), `thickness`
  (0,02 — «толщина» поверхностей как доля расстояния, не меньше шага луча), `max_distance` (60 м; затухание с 70 %).
* Проход (`RendererRD::ContactShadows`, `shaders/effects/contact_shadows.glsl`): точка из глубины → луч к свету шагами
  с шумом по кадрам (TAA / DLSS усредняют) → проекция шага на экран, глубина там → «за поверхностью, но не дальше
  толщины» — тень; ближние попадания темнее, дальние мягче; гаснет у края экрана и с расстоянием. Маска R8 в буферах
  рендера, разрешение — внутреннее (до апскейла).
* Непрозрачный проход берёт `min(тень, маска)` для этого света (привязка 38). Прозрачные, поздний непрозрачный (вода
  E4), тени — белая маска: у них глубина не та, по которой считалась маска.
* Только Forward+ с предпроходом глубины, один вид (без VR). Цена по оценке — 0,2–0,5 мс в 1080p (16 чтений глубины
  на пиксель).

```gdscript
if "contact_shadow_length" in sun:   # сборка Mariner
	sun.contact_shadow_length = 0.5  # палуба, ящики, тросы; 1-2 м - постройки
```

### Проверка

* doctest `[Mariner][E11]`: свойство и его ограничение, метод RenderingServer, настройки.
* Сквозная (`mariner/tests/e11/contact_shadows.gd`, lavapipe): ящики на земле, карта тени ящиков не видит (маска
  отбрасывающих) — контактные тени сами затемняют землю у их основания со стороны от солнца (0,6 % кадра), небо не
  тронуто, лучи 3 м — тени длиннее, свет без теней — контактных нет, выключение — исходная картинка.

  ```
  godot --path mariner/tests/e11 --rendering-driver vulkan -s contact_shadows.gd   # «cs_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E11]`.
2. `contact_shadows.gd` на D3D12 и Vulkan — «cs_check ok».
3. Игра: солнцу `contact_shadow_length = 0.5`; палуба (ящики, кнехты, тросы, леера), мостик (приборы на пульте) —
   тени «прилипают» к предметам; нет «ореолов» за силуэтами на фоне далёкого моря (если есть — `thickness` меньше),
   нет шума с TAA/DLSS; F10 — время прохода «Contact Shadows».

## Динамическое непрямое освещение — зонды DDGI (патч E12, `0018`)

До E12 непрямой свет в Forward+ — «окружающий свет» неба (или цвет): в трюме, рубке, под палубой он такой же, как на
открытой палубе, а свет, отражённый от освещённых поверхностей, не учитывается. VoxelGI нужно запекать и ставить в
каждое помещение, SDFGI плохо дружит с движущимся судном. Патч добавляет **DDGI** (Majercik и др., 2019; идея — RTXGI,
X-Ray DG; код свой под Godot): сетка зондов вокруг камеры каждый кадр трассирует лучи по RT-сцене вьюпорта (TLAS E5a) и
заменяет окружающий свет. Это этап DG1 (мировая сетка у камеры); сетка в координатах судна и разделение «небо/лампы» —
следующие этапы.

### Как устроено

* `Environment.ddgi_enabled` и `ddgi_probe_count` (24×8×24), `ddgi_probe_spacing` (2 м → 48×16×48 м),
  `ddgi_rays_per_probe` (128), `ddgi_hysteresis` (0,97), `ddgi_energy`, `ddgi_bias` (0,3 м), `ddgi_specular_occlusion`
  (1); `RenderingServer.environment_set_ddgi()`. Нужны Vulkan с ray query, настройка проекта
  `rendering/raytracing/scene_acceleration_structures` и `Viewport.raytracing_scene_enabled`; иначе — обычный
  окружающий свет (предупреждение один раз). На D3D12 не работает (как E5a/E5c).
* Зонд хранится в слоте «мировая клетка mod размер сетки»: сетка идёт за камерой целыми клетками (с гистерезисом), при
  сдвиге начинают заново только зонды новых клеток. Новые зонды набирают среднее быстро, дальше — гистерезис (при
  резких изменениях — быстрее).
* Лучи (`shaders/raytracing/ddgi_trace.glsl`): сферический Фибоначчи, случайный поворот каждый кадр; попадание —
  альбедо × (солнце и лампы в пределах RT-дальности, в том числе за кадром, с RT-тенями + свет зондов прошлого кадра —
  многократный отскок) + эмиссия; промах — окружающий свет так же, как его считает растеризатор; обратная сторона
  грани — зонд внутри геометрии (> 25 % таких лучей — зонд выключен); вода — френелевское отражение неба.
* Обновление (`ddgi_update.glsl`): рабочая группа на зонд, освещённость 8×8 и моменты расстояния 16×16 в октаэдре с
  рамкой в 1 тексель, рамка считается сразу.
* Шейдер сцены (привязки 39–41): 8 соседних зондов — трилинейно, «обёрнутый» косинус, видимость по Чебышёву, выключенные
  зонды пропускаются, к краю сетки — плавно к окружающему свету. Отражения неба гасятся там, где зонды видят меньше
  света, чем даёт небо (`ddgi_specular_occlusion`) — в помещениях нет «небесного» блеска. Поверхности с SDFGI,
  VoxelGI, лайтмапами — как раньше.
* Лампы в пределах RT-дальности вьюпорта теперь собираются отсечением отдельно (и за кадром); их берёт и трассировщик
  путей E5c.

```gdscript
var env: Environment = $WorldEnvironment.environment
if "ddgi_enabled" in env:          # сборка Mariner
	get_viewport().raytracing_scene_enabled = true
	env.ddgi_enabled = true
	env.ddgi_probe_spacing = 1.5   # судно: палубы ~2,5 м — шаг 1-1,5 м
	env.ddgi_probe_count = Vector3i(32, 12, 32)
```

### Проверка

* doctest `[Mariner][E12]`: свойства и ограничения (счёт зондов под пределы атласа, лучи кратны 32), метод
  RenderingServer, размещение и прокрутка сетки, атласы, повороты лучей.
* Сквозная (`mariner/tests/e12/ddgi.gd`, свой проект с включённой RT-настройкой; lavapipe): закрытая комната с
  дырой в крыше и красной стеной — с DDGI в 3 раза темнее, чем с окружающим светом неба (0,128 против 0,396), солнце
  через дыру добавляет отражённый свет (+18 %), красная стена окрашивает комнату (краснота 0,11 → 0,51), после ухода
  камеры на 4 м и возврата картинка та же, выключение — исходная картинка.

  ```
  godot --path mariner/tests/e12 --rendering-driver vulkan -s ddgi.gd   # «ddgi_check ok»
  ```

### Сдвиг зондов и бюджет на кадр (DG1b, патч `0019`)

* `Environment.ddgi_relocation` (вкл.): зонд внутри геометрии (> 25 % лучей в обратные грани) уходит сквозь ближайшую
  обратную грань, зонд ближе 0,25 шага к поверхности (ровно в плоскости переборки, палубы) — от неё; не дальше 0,45
  шага от своей клетки. Сдвиг хранится у зонда и в текстуре для шейдера сцены (привязка 42); лучи — из сдвинутой
  точки, выборка — по сдвинутым положениям. Закрытая комната (весь свет — утечка): 0,037 → 0,0006; полосы вдоль стен с
  шагом сетки ушли.
* `Environment.ddgi_probes_per_frame` (0 — все): зонды по очереди, но зонды клеток, только что вошедших в сетку, —
  всегда в первом же кадре. Свет реагирует медленнее (полный круг — число зондов / бюджет кадров), цена ровная.
  `RenderingServer.environment_set_ddgi_update()`.
* Проверка (`ddgi.gd`): 256 из 2048 зондов за кадр сходятся к той же картинке (и после прокрутки), со сдвигом утечки
  в закрытой комнате в 60 раз меньше.

### Сетка в координатах судна (DG2, патч `0020`)

Мировая сетка стоит в мире: когда судно идёт, качается и поворачивает, зонды оказываются в других местах
относительно переборок и свет в помещениях пересчитывается (мерцание, полосы, «плывущие» углы). **`DDGIVolume3D`** —
узел-коробка на судне: его зонды движутся и поворачиваются вместе с ним, данные зондов (направления октаэдров,
сдвиги от стен) — в координатах судна и остаются верными при любом движении.

* Свойства: `size` (коробка с центром в узле), `probe_spacing` (1 м; по осям шаг растёт, если зондов больше пределов
  атласа — узел предупреждает), `rays_per_probe`, `probes_per_frame`. Один на World3D
  (`RenderingServer.scenario_set_ddgi_volume()`). Нужен включённый `Environment.ddgi_enabled` — общие настройки
  (гистерезис, энергия, сдвиг, отражения) берутся оттуда.
* Внутри коробки берётся сетка судна поверх мировой, к краю (последняя клетка) — плавно к мировой. **Коробку делать на
  шаг зондов больше помещений с каждой стороны.**
* Лучи зондов судна идут по всей RT-сцене (своё судно, солнце, море, мир вокруг); отскоки берутся из обеих сеток.
* Заодно: **indirect MultiMesh больше не попадает в RT-сцену** (настройка `rendering/raytracing/include_indirect_multimesh`,
  выкл.): буфер экземпляров у них пишет compute отбора под одну камеру (Terra: пирамида видимости + Hi-Z), число
  экземпляров на ЦП неизвестно — GI менялось бы с поворотом камеры и видело старые экземпляры. Для леса — заместители
  на отдельном слое (этап DG-F).

```gdscript
# сцена судна
var gi := DDGIVolume3D.new()
gi.size = Vector3(14, 9, 62)      # корпус и надстройка + 1 м с каждой стороны
gi.probe_spacing = 0.8
gi.probes_per_frame = 3000        # по замеру F10 «DDGI»
$Ship.add_child(gi)
```

* Проверка (`mariner/tests/e12/ship_volume.gd`, lavapipe): комната с лампой на судне, камера на борту, судно кренится
  на 20° и сдвигается на 1,7 м. С сеткой судна картинка сразу после движения меняется на 0,0015 (после схождения —
  0,002), с одной мировой — на 0,19 (0,04 после схождения). Скрытый или удалённый узел — снова мировая сетка.

  ```
  godot --path mariner/tests/e12 --rendering-driver vulkan -s ship_volume.gd   # «ship_check ok»
  ```

### Флора и заместители для лучей (DG-F, патч `0021`)

Лес Terra рисуется через indirect MultiMesh с отбором на GPU под камеру, поэтому в RT-сцену он не попадает (DG2).
Для GI нужны **заместители** — простые фигуры, которые видят только лучи. Качание на ветру им не нужно: зонды стоят
через 1–2 м, рассеянный свет от раскачивания веток не меняется, а сами листья берут свет зондов в той точке, где они
сейчас.

* `GeometryInstance3D.raytracing_mode`:
  * `Default` — рисуется и есть в RT-сцене;
  * `Raytracing Only` — заместитель: не рисуется, не отбрасывает теней в картах теней, не входит в SDFGI, лучи камеры
    трассировщика путей E5c его не видят (а тени и GI в фоторежиме — видят);
  * `Disabled` — рисуется, но в RT-сцене его нет (трава, мелочь, эффекты).
* `GeometryInstance3D.raytracing_opacity` (1) — какую долю лучей задерживает каждая пересечённая поверхность; решается
  для каждого луча отдельно и усредняется гистерезисом зондов. Крона-заместитель 0,5–0,7, сети, такелаж, леера —
  0,2–0,5. Меньше 1 — дороже (лучи проверяют треугольники экземпляра по одному).
* `RenderingServer.instance_geometry_set_raytracing()`.

Заместители в Terra (на стороне Terra, отдельная задача): ствол — цилиндр, крона — 1–3 эллипсоида на дерево, цвет —
средний цвет коры и листвы вида; набор вокруг камеры по расстоянию (60–100 м), без отбора по камере, обновлять с шагом
генерации (2 м / 2,5°), один MultiMesh на вид с `raytracing_mode = Raytracing Only`. Траве — ничего не нужно (indirect, в
RT-сцену не попадает).

```gdscript
var proxy := MultiMeshInstance3D.new()       # заместители крон вида
proxy.multimesh = canopy_multimesh            # эллипсоиды по положениям деревьев (без отбора по камере)
if "raytracing_mode" in proxy:                # сборка Mariner
	proxy.raytracing_mode = GeometryInstance3D.RAYTRACING_MODE_ONLY
	proxy.raytracing_opacity = 0.6
```

* Проверка (`mariner/tests/e12/flora_proxy.gd`, lavapipe; только свет неба, без солнца): ящик под кроной-заместителем /
  ящик на открытом месте — 0,80 (непрозрачность 1), 0,91 (0,5), 1,04 (0); заместители ничего не добавляют в картинку
  растеризатора (ни сетки, ни тени); нарисованная крыша с `Disabled` не затеняет GI (1,00 против 0,77 с RT);
  трассировщик путей показывает небо за заместителем.

  ```
  godot --path mariner/tests/e12 --rendering-driver vulkan -s flora_proxy.gd   # «proxy_check ok»
  ```

### Каналы «небо» и «лампы» (DG3, патч `0022`)

Каждый зонд хранит два канала, каждый со своими отскоками: **небо** — свет, пришедший из окружающего света / неба, и
**лампы** — солнце, лампы, светящиеся материалы. Шейдер сцены складывает их с множителями сразу, без пересчёта
зондов (их гистерезис — 0,5 с и больше):

* `Environment.ddgi_sky_energy` (1) — множитель неба: вспышка молнии (×3…×10 на 0,1 с), быстрая облачность. Он же
  множит отражение неба и окружающий свет там, где сетки нет.
* `Environment.ddgi_lights_energy` (1) — множитель солнца и ламп: ночной режим мостика, приглушённые лампы, затемнение.
* `RenderingServer.environment_set_ddgi_channels()`.
* Гашение отражений неба теперь — по каналу неба: лампа внутри помещения больше не «возвращает» туда отражение неба.
* Цена: второй атлас освещённости на сетку и 16 байт на луч вместо 8.

```gdscript
# молния: вспышка неба на несколько кадров
env.ddgi_sky_energy = 1.0 + flash * 6.0      # flash 1 → 0 за 0,15 с
# ночь на мостике
env.ddgi_lights_energy = 0.3
```

* Проверка (`mariner/tests/e12/channels.gd`, lavapipe, в линейном свете): непрямой свет неба 0,0066 + ламп 0,0668 =
  0,0734 при обоих 0,0735; небо ×3 сразу добавляет 0,0133 (вдвое больше доли неба — 0,0131); зонды от множителей не
  меняются (через 2 кадра и через 40 — одинаково).

  ```
  godot --path mariner/tests/e12 --rendering-driver vulkan -s channels.gd   # «channels_check ok»
  ```

### Море в лучах зондов (DG4, патч `0023`)

Сетка океана E5 кончается недалеко от камеры, а в RT-сцену её обычно и не кладут. Без неё лучи зондов, идущие вниз
мимо корпуса, видят небо под горизонтом, и борт, надстройка, берег подсвечиваются снизу ярким небом. DG4 добавляет в
лучи зондов **бесконечную горизонтальную плоскость моря** там, где ближе нет геометрии:

* `Environment.ddgi_sea_enabled` (выкл.), `ddgi_sea_level` (0 м, мировой Y — средний уровень, волны не учитываются),
  `ddgi_sea_color` (0,02; 0,08; 0,10 — свет из толщи воды, без отражения; светлее и зеленее — мелководье).
* `RenderingServer.environment_set_ddgi_sea(env, enable, level, color)`.
* Попадание в плоскость: отражение неба по Френелю (вода, n = 1,33) + (1 − F) × цвет моря × свет сверху; солнечная
  часть — в канале «лампы» с RT-тенью от корпусов и берега (тень судна на воде темнит и борт).
* Зонд под уровнем моря (вне закрытого корпуса) считается «внутри геометрии»: неактивен или поднимается перемещением
  зондов. Помещения ниже ватерлинии не затронуты — их лучи упираются в корпус раньше.
* Если меш моря сам есть в RT-сцене — ближе по лучу побеждает он (его материал воды, как раньше).

```gdscript
env.ddgi_sea_enabled = true
env.ddgi_sea_level = ocean.global_position.y
```

* Проверка (`mariner/tests/e12/sea.gd`, lavapipe): борт в тени, 20 м, без сетки моря и без земли — без плоскости
  0,0734, с плоскостью 0,0457 (−38 %); светлый цвет моря 0,0784; выключили — снова 0,0734.

  ```
  godot --path mariner/tests/e12 --rendering-driver vulkan -s sea.gd   # «sea_check ok»
  ```

### Террейн в лучах зондов

Движку ничего добавлять не нужно: Terra отдаёт грубую сетку рельефа (тайлы CDLOD низкой детализации вокруг камеры)
как `MeshInstance3D` с `raytracing_mode = Raytracing Only` (DG-F) — в кадре её нет, лучи зондов её видят
(трассировка пути — только вторичными лучами). Без неё лучи зондов у берега видят небо под рельефом.

### Известные ограничения

* Обновление всех зондов: 24×8×24×128 ≈ 0,6 млн лучей; на RTX — порядка 1 мс (замерить F10 «DDGI»); если дорого —
  `ddgi_probes_per_frame = 1500`.
* Террейн для лучей — грубые тайлы Terra как `Raytracing Only` (см. выше); море — плоскость DG4.

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E12]` (70/70 Mariner).
2. `mariner/tests/e12/ddgi.gd`, `ship_volume.gd`, `flora_proxy.gd`, `channels.gd`, `sea.gd` на Vulkan — «ddgi_check ok»,
   «ship_check ok», «proxy_check ok», «channels_check ok», «sea_check ok»; на D3D12 —
   предупреждение и обычный свет.
3. Игра на Vulkan: включить как выше; трюм, рубка, под палубой — темнее, у освещённых проёмов — отражённый свет, нет
   светлых полос в углах; F10 — время «DDGI»; прогулка по судну без мерцания при сдвиге сетки. С `DDGIVolume3D` на
   судне — в шторм (качка) свет в рубке и трюме не «плывёт».

## Отсечение закрытого по глубине прошлых кадров (патч E13, `0024`)

Штатное отсечение Godot по окклюдерам требует расставлять `OccluderInstance3D` и растрирует их на ЦП (Embree). E13
даёт то же без окклюдеров — для **всех** экземпляров (судно, порт, постройки, куски вокселей, лампы), по тому, что
уже нарисовано (идея — coverage buffer CryEngine, Hi-Z X-Ray; код свой под Godot):

1. После предпрохода глубины compute-проход уменьшает глубину до сетки 256×144 (`hiz_buffer_width`): в ячейке —
   расстояние до **самой дальней** поверхности, «пусто», если в ячейке есть небо.
2. Сетка читается асинхронно (`buffer_get_data_async`, без ожидания GPU; приходит через 1–3 кадра).
3. Перед отбором `RendererSceneCull` перепроецирует свежую сетку в текущую камеру: каждая ячейка — маленький квадрат
   на своём расстоянии, переносится из камеры того кадра в нынешнюю; ячейки, которые ничто не накрыло (только что
   открывшиеся части вида), остаются «пустыми» — **там ничего не отсекается**. Работает на всех потоках.
4. Результат — в штатный `HZBuffer`, по которому отбор уже проверяет рамки экземпляров.

* `Viewport.use_hiz_occlusion_culling` (выкл.), для корневого окна — настройка
  `rendering/occlusion_culling/use_hiz_occlusion_culling`; `RenderingServer.viewport_set_use_hiz_occlusion_culling`.
* **Камера на судне:** `Viewport.hiz_occlusion_reference` — глобальный transform судна **каждый кадр**,
  `hiz_occlusion_reference_radius` — размер судна (м). Поверхности ближе радиуса переносятся вместе с судном, дальше —
  с миром. Без этого на ходу рубка «отстаёт» и прячет то, что рядом с ней.
* Пока включено, заменяет `OccluderInstance3D`-отсечение этого окна. Только Forward+, один вид (не XR), перспектива.
* Отладка: `Viewport.debug_draw = Occluders` показывает перепроецированную сетку.

```gdscript
get_viewport().use_hiz_occlusion_culling = true
get_viewport().hiz_occlusion_reference_radius = 120.0   # длина судна
func _process(_d):
    get_viewport().hiz_occlusion_reference = ship.global_transform
```

**Чего не бывает и что бывает.** Камера движется — запаздывания нет (открывшееся — «пусто», не отсекается). Если
что-то открывает вид **само** (дверь, чужое судно отошло) — спрятанное за ним появится на 1–3 кадра позже; штатный
таймер `rendering/occlusion_culling/jitter_projection` (вкл.) дополнительно держит объект видимым 9 кадров, прежде чем
отсечь, — мерцаний нет.

**Цена.** GPU: проход по глубине — сотые доли мс. ЦП: перепроекция 256×144 ячеек — 1,2 мс на 2 слабых облачных ядрах,
на настольном CPU с 8+ потоками ожидаемо 0,1–0,2 мс (замерить: F10 / профайлер «Reproject Hi-Z Occlusion»); дороже —
`hiz_buffer_width = 160`.

### Проверка

* doctest `[Mariner][E13]` (4): API; перепроекция той же камеры, небо, отсутствие данных; сдвиг камеры — открывшаяся
  полоса «пустая», за ней не отсекается; разворот — ничего; опорная система судна (стена судна в 10 м едет с ним,
  стена в 100 м — нет).
* `mariner/tests/e13/hiz.gd` (lavapipe, три окна на один мир с одной камерой: A — E13, B — без, C — E13 без опорной
  системы; таймер отсечения выключен — строже всего):
  * стоя: A рисует 4 объекта против 425 у B (стена + 3 ящика перед ней), картинки совпадают попиксельно;
  * камера проходит край стены по 0,2 м/кадр: 70 кадров — 0 отличающихся пикселей, отсечение во всех кадрах;
  * «судно» с камерой и рубкой идёт 1 м/кадр и поворачивает 0,4°/кадр: с опорной системой — 0 пикселей (рисует
    106–141 объект против 256–301), без неё — до 640 неверных пикселей (вот зачем она).

  ```
  godot --path mariner/tests/e13 --rendering-driver vulkan -s hiz.gd   # «hiz_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E13]` (74/74 Mariner).
2. `mariner/tests/e13/hiz.gd` на Vulkan и на D3D12 — «hiz_check ok» (E13 не требует RT).
3. Игра: включить на главном окне + опорная система судна; в порту / у острова F10 — число объектов в кадре и вызовов
   отрисовки меньше; прогулка по судну и проход судна мимо построек — без «выскакивающих» объектов.

## Instance-параметры шейдеров и тени indirect MultiMesh (патч E14, `0025`, `0026`)

### E14a — instance-параметры занимают столько ячеек, сколько используют (`0025`)

Ошибка, найденная Terra (`veg_perf_plan`, замер 01.11): каждый экземпляр с `instance uniform` в шейдере занимал **16**
ячеек общего буфера (`rendering/limits/global_shader_variables/buffer_size`, по умолчанию 65 536 → не больше **4096**
таких экземпляров), сколько бы параметров ни было. Не влезшие получали смещение −1 и читали чужие параметры, а неудача
запоминалась — каждая следующая попытка падала на «instance_buffer_pos.has(p_instance)».

* Теперь экземпляр берёт `наибольший индекс параметра + 1` ячеек (у растений Terra — 1–4); если материал сменился на
  такой, которому нужно больше, — перевыделение.
* Неудача не запоминается (следующая смена материала пробует снова), сообщение — одно, дальше только счёт.
* Поиск свободного места — с подсказки, а не с начала буфера: создание тысяч экземпляров было квадратичным.
* Проверка: doctest `[Mariner][E14a]` (сколько ячеек просит экземпляр, перевыделение, повтор после неудачи);
  `mariner/tests/e14/instance_uniforms.gd` (lavapipe): 12 000 экземпляров по 2 параметра — 0 ошибок, первый, средний и
  последний показывают свои цвета, после перехода на материал с 4 параметрами и после пересоздания половины — тоже.
  Сток на том же тесте: **13 903** ошибки «Too many instances» + столько же «instance_buffer_pos», цвета чужие.

### E14b — тени indirect MultiMesh: каждый каскад рисует только своё (`0026`)

Раньше каждый проход тени (каскад солнца, прожектор, грань точечного света) рисовал **все** экземпляры indirect
MultiMesh — ближний каскад размером в несколько метров рисовал весь лес. Теперь:

```gdscript
RenderingServer.multimesh_set_indirect_shadow_culling(multimesh_rid, true)
```

* Перед тенями compute-проход движка для каждого прохода тени копирует в отдельную секцию экземпляры, чья
  ограничивающая сфера касается прохода (4 боковые плоскости каскада / прожектора / грани), со своими командами
  отрисовки; проход рисует свою секцию.
* Генератору (compute Terra) менять ничего не нужно: берутся экземпляры и число, которые он пишет для камеры (число —
  `instance_count` команды первой поверхности). Можно и иначе: писать в «теневые» группы всех отбрасывающих в пределах
  дальности тени, а каскады разберут сами.
* Сфера — по AABB сетки (по её custom AABB, если задан: оставьте запас на качание от ветра) × наибольший масштаб
  экземпляра. Только 3D-преобразования.
* `RenderingServer.multimesh_get_shadow_command_buffer_rd_rid(multimesh)` — команды секций (по 5 `uint32` на
  поверхность, второе — число экземпляров в проходе): для строки F3 Terra.
* Проверка: doctest `[Mariner][E14b]` (плоскости ортогонального и перспективного прохода, в пространстве MultiMesh);
  `mariner/tests/e14/shadow_cull.gd` (lavapipe): 6400 столбов на 400×400 м одним indirect MultiMesh, солнце с 4
  каскадами до 150 м — каскады рисуют **218 / 719 / 3896 / 6150** вместо 6400 каждый, кадр 300 → 102 мс,
  картинка совпадает попиксельно.

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E14a]`, `[Mariner][E14b]` (77/77 Mariner).
2. `godot --path mariner/tests/e14 --rendering-driver vulkan -s instance_uniforms.gd` — «iu_check ok», в журнале нет
   «Too many instances»; `-s shadow_cull.gd` — «msc_check ok».
3. Terra: включить `multimesh_set_indirect_shadow_culling` для групп с тенью; `veg_bench.bat` — фазы с вокселями без
   ошибок «Too many instances», тени леса дешевле (F3: вызовы и экземпляры по каскадам).

## Размытие движением (патч E15a, `0027`)

Размытие по векторам движения кадра — по идее McGuire и др. «A Reconstruction Filter for Plausible Motion Blur»
(I3D 2012), реализация своя под Forward+: compute-проходы после апскейла (DLSS/FSR 2) на HDR-цвете, до глубины резкости.

1. Скорость каждого пикселя в пикселях: собственное движение объектов + движение камеры с весом, × доля кадра,
   не длиннее предела; для неба (векторов нет) — движение камеры на его глубине.
2. Плитки (размер = предел длины): самая длинная скорость в плитке, затем — среди соседних 3×3.
3. Сбор: вдоль скорости соседей и своей (через раз), выборки с весом по глубине — что впереди, размазывается сюда;
   что позади — видно сквозь размытие этого пикселя (края быстрого предмета прозрачны, фон за ним резкий).

Настройки — в `CameraAttributes` (Practical и Physical), группа Motion Blur:

* `motion_blur_enabled` (выкл.);
* `motion_blur_intensity` (0,5) — доля движения за кадр, как угол затвора / 360° (0,5 = 180°); при низкой частоте
  кадров размытие длиннее, как у настоящего затвора;
* `motion_blur_camera_motion` (1) — вес движения самой камеры: 0 — размываются только движущиеся предметы (поворот
  головы, качка — без размытия), 1 — как видит камера. То, что движется вместе с камерой (палуба судна), от движения
  камеры не размывается никогда;
* `motion_blur_max_length` (0,04 высоты кадра ≈ 43 пикс. в 1080p);
* настройка проекта `rendering/camera/motion_blur/samples` (12).

Нужны векторы движения: TAA, FSR 2 или DLSS (у игры — DLSS), иначе
`RenderingServer.viewport_set_force_motion_vectors(get_viewport().get_viewport_rid(), true)` (теперь доступно из
скриптов). Без них — одно предупреждение и без размытия.

```gdscript
var ca := CameraAttributesPractical.new()
ca.motion_blur_enabled = true
ca.motion_blur_camera_motion = 0.3   # качка и повороты — слегка
$Camera3D.attributes = ca
```

### Проверка

* doctest `[Mariner][E15a]`: свойства и значения по умолчанию у обоих классов, ограничения, метод RenderingServer,
  настройка проекта.
* `mariner/tests/e15/motion_blur.gd` (lavapipe): ящик идёт 0,25 м/кадр — без размытия 0 смазанных пикселей в строке,
  с 0,5 — 4,6, с 1,0 — 10; ничто не движется — картинка попиксельно та же; камера панорамирует над неподвижным:
  `camera_motion` 0 — 0, 1 — 2.

  ```
  godot --path mariner/tests/e15 --rendering-driver vulkan -s motion_blur.gd   # «mb_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходит `[Mariner][E15a]` (78/78 Mariner).
2. `mariner/tests/e15/motion_blur.gd` — «mb_check ok».
3. Игра (DLSS): включить в атрибутах камеры; на ходу — пена и волны у борта смазаны, палуба резкая; F10 — время
   «Motion Blur».

## Оптика объектива: блики и грязь (патч E15b, `0028`)

Свет ярче порога даёт **блик объектива**, как отражения между линзами: ряд «призраков» на линии через центр кадра и
кольцо (ореол), с цветной каймой; солнце (самый яркий направленный свет) добавляет **лучи-звезду** и сияние —
по видимой доле его диска (глубина вокруг солнца: за мачтой или облаком из геометрии лучи гаснут) и с затуханием у
краёв кадра. **Грязь / капли на объективе** — текстурой: блик и сияние солнца ярче там, где она светлая. Ночью лампы
судов, маяк, огни порта дают свои призраки и ореолы тем же путём. Идея — CryEngine (LensOptics) и X-Ray, разбор
Chapman «Pseudo Lens Flare»; реализация своя: compute после DOF на HDR-цвете (до тонмаппинга и glow).

1. Яркое выше порога → в четверть разрешения.
2. Призраки и ореол: отражение через центр кадра, ослабление к краю линзы, цветная кайма, тон (теплее в центре).
3. Размытие (два прохода), сложение с кадром × (1 + грязь); солнце: лучи по лопастям диафрагмы (неподвижны в кадре),
   сияние, подсветка грязи вокруг солнца.

Настройки — `CameraAttributes`, группа Lens Flare:

| свойство | по умолчанию | что |
|---|---|---|
| `lens_flare_enabled` | выкл. | |
| `lens_flare_intensity` | 0,02 | яркость призраков и ореола |
| `lens_flare_threshold` | 4 | яркость HDR, с которой начинается блик |
| `lens_flare_ghosts`, `_ghost_spacing` | 4, 0,35 | число призраков и шаг |
| `lens_flare_halo_width` | 0,45 | радиус кольца (доля высоты кадра), 0 — без кольца |
| `lens_flare_chromatic` | 0,006 | цветная кайма |
| `lens_flare_sun_streaks`, `_streak_count` | 1, 6 | лучи и сияние солнца, число лучей |
| `lens_dirt_texture`, `lens_dirt_intensity` | —, 1 | грязь / капли (чёрное — чисто) |

```gdscript
ca.lens_flare_enabled = true
ca.lens_dirt_texture = preload("res://fx/lens_drops.png")   # в дождь / брызги — смена текстуры
ca.lens_dirt_intensity = 2.0
```

### Проверка

* doctest `[Mariner][E15b]`: свойства и значения по умолчанию у обоих классов, ограничения, методы RenderingServer.
* `mariner/tests/e15/lens_flare.gd` (lavapipe): яркая лампа слева вверху — в противоположной четверти кадра без блика
  0, с бликом 0,019, с белой грязью ×3 — 0,077 (ровно ×4), порог выше лампы — 0; солнце в чёрном небе — на луче
  0,22, между лучами 0,095, стена перед солнцем — 0.

  ```
  godot --path mariner/tests/e15 --rendering-driver vulkan -s lens_flare.gd   # «lf_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходит `[Mariner][E15b]` (79/79 Mariner).
2. `mariner/tests/e15/lens_flare.gd` — «lf_check ok».
3. Игра: включить в атрибутах камеры, подобрать `threshold` под экспозицию (с авто-экспозицией — выше); на закате —
   звезда солнца и призраки от дорожки на воде, за мачтой — гаснут; ночью — ореолы огней. F10 — «Lens Flare».

## Параллакс с самозатенением и глубиной рельефа (патч E16, `0029`)

Штатный «глубокий параллакс» Godot (`heightmap_deep_parallax`: послойный поиск с уточнением) рисует рельеф по карте
высот, но рельеф плоский для света и для глубины. E16 добавляет то, что есть в SPOM CryEngine и в X-Ray (идеи; код
свой — генерация шейдера `BaseMaterial3D`):

* **`heightmap_self_shadow`** (+ `heightmap_self_shadow_strength`, 1) — рельеф затеняет сам себя от главного света
  (первый направленный — солнце): от найденной параллаксом точки карта высот просматривается вдоль света до верха
  рельефа, выступ над лучом закрывает свет, ближний — сильнее (мягкая полутень). Действует только на солнце —
  окружающий свет и лампы не трогает.
* **`heightmap_depth_offset`** — глубина пикселя — это глубина точки рельефа (ниже поверхности сетки, вдоль луча
  взгляда, насколько параллакс сдвинул текстуру), а не плоской сетки: предметы на палубе/мостовой «садятся» в
  углубления, контактные тени (E11), SSAO и карты теней видят рельеф (`LIGHT_VERTEX` — в точке рельефа). Пишет
  `DEPTH` — для этого материала отключается ранний тест глубины (дороже; включать на близких поверхностях).

Для своих шейдеров (рельеф Terra, облачные тени и т. п.) — две новые встроенные переменные `fragment()`:
`MAIN_LIGHT_DIRECTION` (только чтение, view space, на первый направленный свет) и `MAIN_LIGHT_SHADOW` (множитель тени
этого света; 1 — без изменения). Forward+ и Mobile; в Compatibility — без действия.

```gdscript
var m := StandardMaterial3D.new()
m.heightmap_enabled = true
m.heightmap_texture = preload("res://textures/deck_planks_height.png")
m.heightmap_deep_parallax = true
m.heightmap_self_shadow = true
m.heightmap_depth_offset = true   # только для близких: палуба, настил, мостовая порта
```

**Исправление стокового Godot (там же).** Шейдер, пишущий `DEPTH`, в предпроходе глубины и в тенях подменялся общим
материалом по умолчанию (плоская глубина), и в цветовом проходе его пиксели не проходили тест глубины — пропадали.
Теперь у такого шейдера свой проход глубины (Forward+ и Mobile). Заодно фиктивный рендер хранит код шейдера
(`shader_get_code` без GPU — для тестов и конвертации материалов).

### Проверка

* doctest `[Mariner][E16]` (2): встроенные переменные (тип, только чтение, только `fragment()`); свойства; созданный
  шейдер (глубокий / простой параллакс, обычная / перевёрнутая карта) разбирается как spatial и использует их только
  когда включено.
* `mariner/tests/e16/parallax.gd` (lavapipe): кирпичный узор, низкое солнце — пол без самозатенения 0,626, с ним 0,550
  (без солнца 0,147), сила 0 — 0,626; красный столб сквозь пол — 160 пикселей видно при плоской глубине, 185 с
  глубиной рельефа (до исправления `DEPTH` пол с ней пропадал целиком); свой шейдер с `MAIN_LIGHT_SHADOW = 0` — 0,1686,
  ровно как без солнца.

  ```
  godot --path mariner/tests/e16 --rendering-driver vulkan -s parallax.gd   # «px_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E16]` (81/81 Mariner).
2. `mariner/tests/e16/parallax.gd` — «px_check ok».
3. Игра: палуба/настил/мостовая с картой высот — включить самозатенение; при низком солнце швы и выбоины в тени с
   солнечной стороны нет; с `depth_offset` — ящики и ноги «стоят» в швах. F10 — цена материала (самозатенение —
   12 выборок карты на пиксель).

## Раннее отсечение по глубине у шейдера с `DEPTH` (патч E16b, `0112`)

Шейдер, который пишет `DEPTH` (E16: глубина рельефа параллакса), теряет раннее отсечение по глубине: в цветовом
проходе каждый растеризованный пиксель, включая закрытые, проходит весь `fragment()` и только потом отбрасывается
сравнением с предпроходом. На стенде Terra (рельеф с глубиной параллакса, 1,23 Мп) эта перерисовка стоила 8 мс
цветового прохода на ровном месте и 16–18 мс на склоне и в кратере (замер `soil_perf` / `soil_perf_nz` 19.11.2026).

* `render_mode depth_farther` — шейдер обещает, что `DEPTH` только дальше геометрии. Во фрагментном шейдере
  объявляется `layout(depth_less) out float gl_FragDepth` (обратная глубина: дальше — меньше).
* Цветовой проход после предпрохода для такого шейдера сравнивает `GREATER_OR_EQUAL` вместо `EQUAL`: результат тот
  же (предпроход записал ближайшую из записанных глубин), но видеокарта отбрасывает закрытые пиксели по глубине
  геометрии до шейдера. В предпроходе и в тенях объявление действует так же.
* Нарушение обещания — неопределённая глубина пикселя (как у любого консервативного объявления глубины); в шейдере
  надёжно: `DEPTH = min(новая, FRAGCOORD.z)`.
* Файлы: `shader_types.cpp` (режим), `scene_shader_forward_clustered.{h,cpp}` (флаг, определение
  `DEPTH_FARTHER_USED`, сравнение), `scene_forward_clustered.glsl` (объявление). Mobile и Compatibility режим
  принимают и не используют.
* Проверка: стенд Terra, `shots.bat soil_perf` до и после (проходы «Render Motion Pass», «Render Depth Pre-Pass»),
  картинка та же.

## Звук на открытом месте: воздух, задержка, ФНЧ голоса (патч AU1, `0114`)

Воздух гасит высокие частоты намного быстрее низких (ISO 9613-1, 20 °C и 50 %: 1 кГц — 4,7 дБ/км, 4 кГц — 30,
8 кГц — 105): далёкий выстрел теряет треск и сохраняет «тело». У `AudioStreamPlayer3D` была только полка ВЧ 5 кГц,
глубина которой идёт от громкости, а не от расстояния.

* `AudioServer.set_air_conditions(температура_°C, влажность_%, давление_кПа = 101.325)` — воздух для 3D-звуков.
  Под условия и частоту микшера сервер подбирает срез ФНЧ из 8 однополюсных звеньев под кривую ISO на 24 расстояниях
  (5 м — 5 км, наименьшие квадраты в дБ по 250 Гц — 12 кГц, потери глубже −40 дБ не сравниваются — они маскируются, а
  их подгонка портила 2–4 кГц; ошибка 0,6 дБ на 100 м, 1,2–1,3 дБ на 300 м — 1 км). Подбор — около 5 мс на главном
  потоке, только при смене условий (шаг 0,25 °C, 1 %, 0,25 кПа). Проверка на слух и замером: Terra,
  `shots.bat soil_sound` (20.11: фильтр в миксере совпал с расчётом до 0,2 дБ).
  `get_air_cutoff_hz(d)`, `get_air_absorption_db(f, d)`, `get_speed_of_sound()`, `get_air_conditions()`.
* `AudioStreamPlayer3D.air_absorption` (0 — выкл., 1 — физично; множитель расстояния) — фильтр воздуха по расстоянию
  до ближайшего слушателя; с полкой `attenuation_filter_*` не связан.
* `propagation_delay` — звук, запущенный `play()`, слышен через расстояние / скорость звука (точно до отсчёта:
  сервер сначала микширует тишину). Задержка задаётся при старте.
* `lowpass_cutoff_hz` — свободный ФНЧ 12 дБ/окт (окклюзия из скрипта), 0 — выкл.
* Доплер берёт скорость звука из условий (было 343, при 20 °C стало 343,2).
* Фильтр голоса — один раз на голос, по исходным отсчётам до панорамы (не на каждую шину и канал); коэффициенты
  плавно идут к новому срезу за проход микшера. По умолчанию всё выключено — поведение как раньше.
* Файлы: `servers/audio/audio_air.h` (новый, без зависимостей), `audio_server.{h,cpp}`,
  `scene/3d/audio_stream_player_3d.{h,cpp}`, `doc/classes/AudioServer.xml`, `AudioStreamPlayer3D.xml`.
* Тесты: `tests/mariner/test_mariner_au1.cpp` (`[Mariner][AU1]`: ISO, таблица срезов, каскад, API). Terra:
  `godot --headless -s res://test/sound_air_check.gd` печатает срезы в трёх погодах; `TerraSoundscape` отдаёт серверу
  температуру, влажность и давление погоды.

## Полоса-провал на голосе (патч AU1b, `0115`)

Над пористой землёй далёкий звук теряет полосу 125 Гц — 1 кГц (ISO 9613-2, затухание над землёй: до 13–14 дБ на
250–500 Гц на 300 м при высотах 1,7 м). У голоса AU1 были только ФНЧ и громкость — провал превращался в общее
ослабление.

* `AudioStreamPlayer3D.peak_eq_hz` / `peak_eq_db` / `peak_eq_q` — одна полоса (peaking EQ по Audio EQ Cookbook) после
  фильтра воздуха и свободного ФНЧ, один раз на голос до панорамы; 0 дБ — выкл. (по умолчанию). Коэффициенты плавно
  идут к новым за проход микшера (линейно: область устойчивости биквада выпукла).
* `AudioAir::peak_coeffs` / `peak_db`, `AudioServer::set_playback_peak_eq`; тесты `tests/mariner/test_mariner_au1b.cpp`
  (`[Mariner][AU1b]`).
* Terra: `TerraSoundPaths` сводит потери пути к громкости, срезу и провалу; ошибка против ISO на 300 м — ровная земля
  4,9 → 1,9 дБ, холм 2,3 → 1,8, лес 3,5 → 1,7. Стенд `shots.bat sound_path`.

## Материал один раз: `render_mode material_prepass` (патч GB4, `0113`)

Forward+ исполняет `fragment()` непрозрачного материала дважды: в предпроходе (ради нормали и шероховатости для GTAO,
трассировки и экранных зондов) и в цветовом проходе. У тяжёлого материала это большая часть кадра: рельеф стенда Terra
при 1,23 Мп — 8–19 мс в предпроходе и 17–37 мс в цветовом проходе (замеры `soil_perf*` 19–20.11.2026).

* `render_mode material_prepass` — предпроход сохраняет итог `fragment()`: нормаль и шероховатость (как и раньше),
  альбедо и класс поверхности в тонком G-буфере (GB1), а AO, `MAIN_LIGHT_SHADOW` и `WET_FILM` — во второй цели тонкого
  G-буфера (новая, `gbuffer_aux`, RGBA8; альфа 1 — поверхность с этим режимом). Цветовой проход (списки непрозрачного
  и движения) читает их в пикселе вместо `fragment()` и только освещает.
* Пиксель, где предпроход нарисовал поверхность другого вида (альфа второй цели 0), отбрасывается.
* Такая поверхность в списке непрозрачного запрашивает тонкий G-буфер (а значит, и предпроход).
* Где буферов нет (зонды отражений, трассировщик пути, несколько видов), флаг сцены
  `SCENE_DATA_FLAGS_MATERIAL_PREPASS` выключен — `fragment()` исполняется как раньше.
* Не передаются: `EMISSION`, SSS, подсветка сзади, кайма, лак, анизотропия, `ALPHA` — материалам с ними режим не
  подходит. С записью `DEPTH` нужен ещё `render_mode depth_farther` (E16b): цветовой проход тогда оставляет глубину
  геометрии, она не дальше записанной.
* Точность: альбедо — 8 бит на канал после корня, нормаль — «best fit» в 24 бита, шероховатость — 7 бит.
* Файлы: `shader_types.cpp`, `scene_shader_forward_clustered.{h,cpp}`, `render_forward_clustered.{h,cpp}`,
  `render_scene_data_rd.{h,cpp}`, `scene_data_inc.glsl`, `scene_forward_clustered.glsl`,
  `scene_forward_clustered_inc.glsl` (привязка 66).
* Проверка: стенд Terra, `shots.bat soil_perf_mp` — замер «А / Б» и кадры для сверки картинки. Тестов движка для
  патча пока нет.

## Стриминг мипов текстур (патч E17, `0030`)

Без стриминга Godot держит в видеопамяти все мипы каждой загруженной текстуры: большая карта или порт с сотнями
2K/4K-текстур упираются в VRAM, хотя на экране вдали нужны только мелкие уровни. E17 — стриминг уровней по нужде
экрана, как в CryEngine (идея; код свой, под устройство `CompressedTexture2D` и сцены Godot):

* **Загрузка.** Большая текстура с мипами в формате «image» (импорт VRAM Compressed / VRAM Uncompressed — так Godot
  импортирует всё 3D) читает из `.ctex` только уровни от `resident_size` (64 пикс.) и мельче; размер она сообщает
  полный. Lossless / Lossy / Basis и текстуры меньше `min_texture_size` (512) грузятся целиком, как раньше.
* **Нужда экрана.** После отсечения каждого вида сцена берёт видимые сетки и MultiMesh: пикселей экрана на метр в
  ближайшей точке их AABB × плотность UV поверхности (метров на единицу UV; новое поле `SurfaceData.uv_density` —
  считается из площадей треугольников при создании поверхности, сохраняется в `ArrayMesh`, для сохранённых раньше
  сеток считается один раз при загрузке) × масштаб; максимум — на материал, оттуда — всем его текстурам (параметры,
  умолчания шейдера, next_pass; тайлинг `uv1_scale` учитывается). Без ожидания потока рендера.
* **Стример** (главный поток, каждый кадр): нужный уровень = log2(размер / нужда) + `mip_bias`, с округлением к
  более чёткому; если всё вместе не влезает в `budget_mb` — все текстуры огрубляются на одинаковое число уровней;
  недостающие уровни читаются из файла в рабочих потоках (`max_loads_in_flight`, сначала где разрыв больше и где ближе)
  и подменяют данные текстуры под тем же RID — материалы и шейдеры не меняются. Вне кадра или когда деталь не нужна —
  после `drop_delay` (3 с) уровни отпускаются; при превышении бюджета — сразу.

Настройки `rendering/textures/streaming/*`: `enabled` (выкл. по умолчанию; в редакторе стриминг не работает),
`budget_mb` 1024, `min_texture_size` 512, `resident_size` 64, `mip_bias` 0, `drop_delay` 3,0, `max_loads_in_flight` 4
(все, кроме `enabled`, `min_texture_size` и `resident_size`, читаются каждый кадр).
`CompressedTexture2D.get_streaming_mip()` — загруженный уровень (−1 — грузилась целиком); `get_image()` такой текстуры
читает полный образ из файла.

**Ограничения.** Шейдеры с UV не из сетки (мировые / triplanar: рельеф Terra, океан) оцениваются по UV сетки — может
быть грубее нужного; для них — `min_texture_size` выше их размера или другой режим сжатия. Текстуры только для 2D не
измеряются и остаются на нижнем уровне (2D импортируется Lossless — не стримится). Пока текстура подгружается, в первые
кадры видна мелкая версия.

```ini
; project.godot
[rendering]
textures/streaming/enabled=true
textures/streaming/budget_mb=2048
```

### Проверка

* doctest `[Mariner][E17]` (6): плотность UV (квад, тайлинг, линии, сохранение, сжатые сетки без поля); формулы
  пикселей на метр (перспектива / орто), расстояния до AABB, нужного уровня; подгонка под бюджет; частичное чтение
  `.ctex` (RGBA8 и BC1 — с любого уровня байт в байт), lossless не стримится; стриминг `CompressedTexture2D` с
  подставленной нуждой (64 пикс. → уровень 2 → 0, бюджет → 1, вне кадра → назад к 3 после задержки); мелкие и при
  выключенной настройке — целиком.
* `mariner/tests/e17/streaming.gd` (lavapipe): текстура 2048 пикс., у каждого уровня свой цвет (любой недогруженный
  уровень изменил бы картинку), пол 4 м, сравнение с той же текстурой целиком:
  * загрузка — уровень 5 (0,02 МиБ вместо 21,3), 0,2 мс против 4–8 мс чтения файла;
  * 60 м — уровень 5 (0,02 МиБ), 6 м — уровень 3 (0,33), 0,45 м — уровень 0 (21,3), наклонно 1 м — 0; во всех
    случаях **0 пикселей отличия** от целой текстуры;
  * контроль: `mip_bias` +3 вблизи — уровень 2, отличаются все 230 400 пикселей (значит, сравнение чувствительно);
  * бюджет 4 МиБ вблизи — уровень 2 (1,33 МиБ); бюджет вернули — снова 0;
  * камера отвернулась — через 0,5 с (`drop_delay`) назад на уровень 5.

  ```
  godot --path mariner/tests/e17 --rendering-driver vulkan -s streaming.gd   # «px_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E17]` (87/87 Mariner).
2. `mariner/tests/e17/streaming.gd` — «px_check ok».
3. Игра: включить `textures/streaming/enabled`, F10 / монитор видеопамяти — в порту и на открытой воде память
   текстур должна заметно упасть; при подходе к судну детали подгружаются за несколько кадров; сравнить картинку
   вблизи с выключенным стримингом. Если для рельефа/океана видно мыло — поднять `min_texture_size`.

## GTAO с bent normals (патч E18, `0031`, код из Spartan Engine)

Стоковый SSAO Godot (ASSAO) затемняет «на глаз»: щели и углы получаются темнее, чем в жизни, открытые места не всегда
светлее, направления у затенения нет. E18 — GTAO (ground truth ambient occlusion, Jimenez и др. 2016): по горизонтам
вокруг пикселя считается честная косинусная видимость неба и **bent normal** — среднее открытое направление.
**Код перенесён из Spartan Engine** (`data/shaders/ssao.hlsl`, коммит `cb258a150` — последний под MIT; лицензия
сохранена в шейдере и в `COPYRIGHT.txt`): поиск горизонтов, аналитическая видимость среза, интеграл bent normal,
временное накопление. Переведено с HLSL на GLSL и подогнано под Godot: правое пространство вида, обратная глубина,
буфер нормалей-шероховатости; история сбрасывается при сдвиге камеры (векторы движения в Godot пишутся только в
цветовом проходе, после AO); пороги отбраковки истории мягче (у Spartan их «добивает» TAA, у нас TAA бывает выключен).
Свой — краевой фильтр 4×4 по глубине и нормали.

* **`Environment.ssao_gtao`** — GTAO вместо стокового SSAO (Forward+, один вид; в XR — стоковый). Радиус —
  `ssao_radius` (м), `ssao_intensity` / 2 — показатель степени видимости (2 = как посчитано), `ssao_sharpness` —
  строгость фильтра к краям; `ssao_power`, `_detail`, `_horizon` не используются. Число выборок —
  `rendering/environment/ssao/quality` (низкое = 2 среза × 3 шага, как в Spartan; среднее — 2 × 4; высокое — 3 × 6;
  ультра — 4 × 8).
* **`Environment.ssao_bent_normals`** (вкл.) — окружающий свет неба и проб берётся вдоль bent normal (с картой bent
  normal материала — поверх неё), отражения неба гасятся конусом вдоль него (то же пересечение конусов, что у
  стоковых bent normal map), многократные отскоки (Jimenez) — светлые поверхности не «грязнеют» в углах.
* `RS.environment_set_ssao_gtao(env, enable, bent_normals)`.

```gdscript
var env := $WorldEnvironment.environment
env.ssao_enabled = true
env.ssao_gtao = true          # bent normals включены по умолчанию
env.ssao_radius = 1.0         # палуба/помещения; для порта и корпуса — 2–3
```

### Проверка

* doctest `[Mariner][E18]` (2): свойства и вызов сервера; число выборок по уровням качества.
* `mariner/tests/e18/gtao.gd` (lavapipe): пол между двумя стенами и ящик, свет только от неба (−X — синее, +X —
  красное):
  * открытый пол — как без AO (отношение 1,00), у стены — 0,86, у ящика — 0,84 (стоковый SSAO: 0,81 / 0,84, и он же
    темнит больше, чем надо);
  * bent normals: полоса у +X стены поворачивается к синему небу (синий/красный 1,00 → 1,25), у −X стены — к
    красному (0,92 → 0,73); без них обе полосы одинаковы;
  * металлический гладкий пол: отражение неба у основания стены ×0,83 (затенение отражений), на открытом — ×1,00;
  * накопление: при неподвижной камере разница кадр-к-кадру падает (0,0009 → 0,0006), после сдвига камеры — без
    шлейфа старой картинки;
  * выключение — картинка как без AO; стоковый SSAO после GTAO работает как раньше.

  ```
  godot --path mariner/tests/e18 --rendering-driver vulkan -s gtao.gd   # «gtao_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E18]` (89/89 Mariner).
2. `mariner/tests/e18/gtao.gd` — «gtao_check ok».
3. Игра: на `Environment` сцены — `ssao_enabled` + `ssao_gtao`. Смотреть: стык палубы с надстройкой, такелаж у мачты,
   помещения (углы, мебель), порт (стены у воды). F10 — цена «Process GTAO» против стокового SSAO; качество
   `rendering/environment/ssao/quality` — подобрать (среднее/высокое).

## Свет экранных зондов DDGI: вес по косинусу (патч L1e, `0111`)

**Что было.** С патча L2 гармоники (SH) экранного зонда считались от сияния, в котором тексели ниже горизонта
заполнены зеркальными направлениями. Такой свет симметричен относительно поверхности: его часть L1 вдоль нормали
равна нулю, и освещённость зонда становилась простым средним по полусфере. Всё, что у горизонта (склон напротив,
стенка кратера, камень рядом), весило столько же, сколько зенит. Замер на стенде Terra (RTX 2070 Max-Q, склон в
кратере, наборы `soil_gi2`–`soil_gi4`): грунт под зондами получал около двух третей света неба, который там же даёт
сетка, — тёплая близь и холодная даль (отношение синего к красному 0,87 с зондами, 1,20 с одной сеткой, 1,27 без
DDGI). Не зависит от цвета рельефа в сцене для лучей и от цвета прошлого кадра для попаданий.

**Что сделано.** SH считаются от трассированного света (ноль ниже горизонта, как до L2; заполненное сияние
по-прежнему идёт в грубые отражения) и масштабируются так, чтобы освещённость по собственной нормали зонда была
точной суммой его лучей с весом по косинусу (одна L1 взвешивает полусферу наполовину ровно, наполовину по косинусу).

L1d (чем искали): настройка проекта `rendering/global_illumination/ddgi/screen_probes_reuse_frame` (по умолчанию
включена) отключает цвет прошлого кадра для попаданий лучей экранных зондов.

### Проверка на ПК

1. `build_windows.bat` (меняется `ddgi_screen_probes.glsl`).
2. Стенд Terra: `shots.bat soil_gi4` — отношение синего к красному на грунте вблизи с зондами должно подойти к
   кадру с одной сеткой; `shots.bat soil_rec2` — граница тёплого и холодного на склоне должна уйти.
3. На сервере не собиралось и на видеокарте не проверялось.

## Экранные зонды DDGI только вблизи (патч L1c, `0110`)

**Что было.** Пиксель читает экранные зонды, лежащие на его плоскости, иначе — сетки DDGI. На дальнем грунте под
скользящим углом зонд подходит только полоске пикселей толщиной в один пиксель и длиной в плитку, а свет зонда
(открытое небо) там отличается от света сеток: светлые штрихи на дальних склонах, а при низком масштабе 3D
(динамическое разрешение, 0,5) — ближе и крупнее, до бледных пятен у камней. Замер на стенде Terra (RTX 2070 Max-Q,
кратер, набор `soil_rec2`): штрихи есть при масштабе 0,5 с DLSS, FSR2 и простым растяжением, без камней и без записи
глубины рельефа; нет при 0,77, без экранных зондов и без трассировки.

**Что сделано.** Зонды гаснут по размеру плитки пикселей на поверхности: полностью работают, пока плитка меньше
0,75 м, выключены от 1,5 м (`ddgi_screen_probe_irradiance`). При масштабе 0,77 и 720p это 18–37 м от камеры, при
0,5 — 12–24 м.

### Проверка на ПК

1. `build_windows.bat` (меняется `scene_forward_clustered_inc.glsl` — пересоберутся шейдеры сцены).
2. Стенд Terra: `shots.bat soil_rec2` — штрихов на дальнем склоне при масштабе 0,5 быть не должно.
3. На сервере не собиралось и на видеокарте не проверялось.

## Экранные зонды DDGI без мерцания на мелких камнях (патч L1b, `0109`)

**Что было.** Экранный зонд (L1) каждый кадр ставился на случайный пиксель своей плитки 16×16. На поверхностях мельче
нескольких плиток (мелкие камни на земле) он каждый кадр попадает на другую поверхность: история зонда сбрасывается
(другая плоскость или нормаль), а набор зондов, подходящих пикселю, меняется от кадра к кадру — пиксель переходит
между зондами и сетками DDGI. При стоящей камере свет на камнях мерцает целыми гранями. Замер на стенде Terra
(RTX 2070 Max-Q, DLSS, зерно и резкость выключены, 10 кадров): пикселей с размахом яркости больше 8 / 255 —
0,27–0,45 %, без экранных зондов — 0,02 %; без трассированных теней, GTAO и контактных теней — не меняется.

**Что сделано.** Зонд стоит в центре плитки — при стоящей камере на одной и той же точке поверхности. Случайная
расстановка оставлена настройкой проекта `rendering/global_illumination/ddgi/screen_probes_jitter` (по умолчанию
выключена). Попутно: тексель прошлого зонда без луча (ниже его горизонта) больше не подмешивается в тексель с лучом —
он пустой и затемнял тексели у горизонта там, где нормали двух зондов различались (тем сильнее, чем выше накопление).

### Проверка на ПК

1. `build_windows.bat` (меняются `ddgi_screen_probes.glsl`, `render_ddgi.cpp`, `rendering_server.cpp`).
2. Стенд Terra: `shots.bat soil_probe2` — зонды в центре плитки против случайных и против кадра без зондов, камера
   стоит и едет.
3. На сервере не собиралось и на видеокарте не проверялось.

## Смена масштаба 3D без дрожания картинки (патч E19b, `0108`)

**Что было.** Каждый шаг динамического разрешения (E19) — и любая смена `scaling_3d_scale` — пересоздаёт буферы 3D, а
с ними контекст DLSS. Новый контекст ждёт 4 кадра «прогрева», и эти кадры на экран идёт внутренняя картинка с
джиттером: вся картинка четыре кадра подряд съезжает на 1–2 пикселя. Замер на стенде Terra (RTX 2070 Max-Q, DLSS,
камера стоит, серия 70 кадров, шаг 0,65 → 0,60 на 17-м кадре): сдвиги на кадрах 18–21, разница соседних кадров
2,5–3,4 против 0,4; в сериях без шага — ни одного сдвига. При регуляторе, шагающем раз в полсекунды, — постоянное
подёргивание всей картинки при движении.

**Что сделано.** Контекст DLSS не удаляется вместе с буферами, а откладывается на 8 кадров
(`DLSSEffect::park_context`); буферы с тем же размером вывода забирают его обратно (`create_context`). DLSS продолжает
работать с новым размером рендера: в пределах диапазона своего режима качества — без сброса истории, вне его — с
другим режимом, но без «прогрева». Если на вьюпорте идёт генерация кадров — контекст удаляется сразу, как раньше.

### Проверка на ПК

1. `build_windows.bat` (меняются `dlss.cpp`, `dlss.h`, `render_forward_clustered.cpp`).
2. Стенд Terra: `shots.bat soil_step` — масштаб меняется на 15-м, 30-м и 45-м кадре серии; в строке «сдвиги» после
   шагов не должно быть кадров со сдвигом, «скачков разницы» — не больше одного кадра на шаг.
3. На сервере не собиралось (нет Streamline под Linux) — первая сборка покажет ошибки компиляции, если они есть.

## Динамическое разрешение (патч E19, `0032`)

В шторм, в порту ночью, под дождём время кадра GPU растёт, и fps проседает. E19 держит время кадра: масштаб 3D
(`scaling_3d_scale`) сам опускается, когда GPU не успевает, и возвращается, когда есть запас. Идея — Spartan Engine
(масштаб по времени GPU против цели); код свой: у Spartan цели рендера постоянного размера и меняется только область
рисования, а в Godot эффекты завязаны на размер буферов, поэтому здесь буферы 3D пересоздаются при смене масштаба —
ступенями по 0,05, не чаще раза в полсекунды.

* **`Viewport.dynamic_resolution_enabled`**, `dynamic_resolution_target_ms` (16,67 = 60 fps), `dynamic_resolution_min_scale`
  (0,5); `get_dynamic_resolution_scale()` — текущий масштаб. Верхняя граница — свой `scaling_3d_scale` вьюпорта.
* Для окна игры — настройки `rendering/scaling_3d/dynamic_resolution/enabled`, `target_ms`, `min_scale` (в редакторе не
  действует).
* Регулятор: время GPU вьюпорта (метки времени, как `viewport_set_measure_render_time`), среднее не меньше 8 кадров
  после прошлой смены. Выше 105 % цели — вниз до `масштаб × √(цель / время)` (цена — число пикселей), минимум на ступень;
  ниже 85 % — вверх до ступени, где предсказанное время ≤ 90 % цели. Полоса 85–105 % — без изменений (нет «качелей»).
* Работает с любым `scaling_3d_mode`: билинейный, FSR, FSR2, DLSS (E2). При `OFF` ниже 1 — билинейный. Смена масштаба
  перезапускает историю TAA и временных апскейлеров (один кадр мягче) — поэтому не чаще раза в 0,5 с.
* `RS.viewport_set_dynamic_resolution(viewport, enable, target_ms, min_scale)`, `RS.viewport_get_dynamic_resolution_scale`.

```ini
; project.godot (scaling_3d/mode — лучше DLSS или FSR2: временной апскейлер сглаживает смены)
[rendering]
scaling_3d/dynamic_resolution/enabled=true
scaling_3d/dynamic_resolution/target_ms=16.6667
scaling_3d/dynamic_resolution/min_scale=0.5
```

### Проверка

* doctest `[Mariner][E19]` (2): регулятор (на цели и в полосе — без изменений; вдвое дольше — 0,70; чуть дольше — на
  ступень; минимум и максимум, в том числе вне сетки ступеней; запас — до 0,90 с 0,5 при четверти цели; без замера —
  без изменений); свойства, вызовы сервера, настройки.
* `mariner/tests/e19/drs.gd` (lavapipe): тяжёлый шейдер на весь экран 640×360, 78 мс на кадр в полном разрешении:
  * цель 40 % (31,2 мс) — масштаб 0,60, время 32,0 мс (41 % от полного), картинка действительно рендерится меньше
    (край после растяжения 0 → 4 пикселя);
  * цель втрое больше — назад к 1,00; невозможная цель — стоп на минимуме 0,40; `scaling_3d_scale = 0,9` — потолок
    0,90; выключение — снова свой масштаб.

  ```
  godot --path mariner/tests/e19 --rendering-driver vulkan -s drs.gd   # «drs_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E19]` (91/91 Mariner).
2. `mariner/tests/e19/drs.gd` — «drs_check ok».
3. Игра: DLSS или FSR2 + `dynamic_resolution/enabled`, цель 16,67 мс (или 11,1 для 90 fps). Шторм 10–12 баллов, порт
   ночью, дождь: в F10 время GPU держится у цели, масштаб (`get_window().get_dynamic_resolution_scale()`) ходит
   ступенями; смотреть, не заметны ли смены (один мягкий кадр раз в полсекунды при переходе). Если масштаб «дёргается»
   туда-обратно — сообщить, расширю полосу.

## Цветные полупрозрачные тени (патч E21, `0033`)

В Godot стекло (прозрачный материал) тени от солнца не даёт вовсе, а парусина, тент, бумажный фонарь — дают чёрную тень,
как доска. E21 — тень, сквозь которую проходит свет: под красным стеклом пол красный, под парусом — тёплый полумрак.
Идея — «colored translucency» теней Spartan (в MIT-снимке Spartan этого кода уже нет); код свой.

* **`GeometryInstance3D.shadow_translucent`** — экземпляр не затеняет солнце (первый направленный свет с тенями), а
  пропускает свет, окрашенный тем, что пропускает материал:
  * материал с **backlight** (парусина, листва, бумага) — цвет `backlight` (0,3 по sRGB ≈ 7 % света);
  * иначе — белый, смешанный с альбедо по альфе: красное стекло с альфой 0,6 даёт (1; 0,4; 0,4) света, прозрачное
    белое — почти без тени.
* Как: такие объекты (в пределах дальности теней) уходят из каскадов в свою карту — ортографическую вдоль солнца,
  подогнанную к их рамке каждый кадр, как карта тени судна (E10b). Её рисует штатный «материальный» проход: цвет
  пропускания и расстояние ближайшего полупрозрачного объекта вдоль света. Пиксель дальше этого расстояния получает
  свет × цвет (4 выборки с весами — без лесенки по краям); ближе к солнцу (верх мачты над парусом) — без изменений.
* Размер карты — `rendering/lights_and_shadows/directional_shadow/translucent_shadow_size` (1024).
* Ограничения: только первый направленный свет и Forward+; учитывается ближайший полупрозрачный слой (два паруса друг за
  другом — тень по ближнему); тени таких объектов от ламп (omni/spot) — как раньше, обычные.
* `RS.instance_geometry_set_shadow_translucent(instance, enabled)`.

```gdscript
$Sails/Main.shadow_translucent = true      # материал паруса: backlight_enabled, backlight ≈ (0.35, 0.33, 0.3)
$Bridge/Windows.shadow_translucent = true  # стекло: transparency ALPHA, albedo с альфой
```

### Проверка

* doctest `[Mariner][E21]` (1): свойство, вызов сервера, настройка.
* `mariner/tests/e21/translucent.gd` (lavapipe): белый пол, солнце 45°; красное стекло (альфа 0,6), парусина (backlight 0,3),
  синяя пластина со столбом сквозь неё, непрозрачный ящик:
  * без флага (сток): стекло без тени, парус — чёрная тень (0,002 света);
  * с флагом: под стеклом (0,440; 0,178; 0,178) при открытом полу 0,440 — ровно (1; 0,4; 0,4); под парусом 0,034 — его
    backlight (0,073 света); ящик — по-прежнему полная тень; верх столба над пластиной — без оттенка;
  * солнце повернулось — красное пятно ушло следом.

  ```
  godot --path mariner/tests/e21 --rendering-driver vulkan -s translucent.gd   # «ts_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E21]` (92/92 Mariner).
2. `mariner/tests/e21/translucent.gd` — «ts_check ok».
3. Игра: паруса и тенты — `shadow_translucent` + backlight в материале; окна мостика/рубки — `shadow_translucent`.
   Смотреть: палуба под парусом в солнце (тёплая полутень, не чёрная), свет сквозь окна в помещение, отличительные
   огни/витражи. F10 — цена прохода «Render Translucent Shadow».

## Столкновение частиц с экраном (патч E22, `0034`)

GPU-частицы в Godot сталкиваются только с узлами `GPUParticlesCollision*` (ящики, сферы, SDF, карта высот) — для
судна это ручная расстановка коллайдеров по всей палубе. E22 — частицы, которые сталкиваются с тем, что видит камера:
дождь ложится на палубу, брызги — на надстройку, искры отскакивают от борта, без единого коллайдера. Идея —
столкновение с буфером глубины Spartan; код свой.

* **`GPUParticles3D.collision_screen_space`** (по умолчанию выключено). Нужны `local_coords = false` и
  `ParticleProcessMaterial.collision_mode` = rigid или hide on contact; штатные коллайдеры работают вместе с ним.
* Как: после prepass глубины (в половинном разрешении, ближайшая из 2×2) пишется текстура «мировая нормаль +
  расстояние от камеры»; шейдер частиц проецирует частицу на экран и, если она ушла под видимую поверхность не глубже
  «толщины» (скорость × шаг + размер), выталкивает её по нормали — дальше штатный отскок/трение/исчезновение.
* Ограничения (природа метода): за кадром и за более близкими объектами поверхность неизвестна — там частицы падают как
  раньше (дождь за стеной не ложится на невидимый пол); тонкие предметы с ребра ловятся хуже. Буфер прошлого кадра
  не нужен — используется текущий prepass, частицы обсчитываются в следующем кадре.
* **Важно:** такие частицы рисовать материалом, который не пишет глубину (прозрачным / additive), иначе они
  сталкиваются сами с собой и «висят» у эмиттера.
* Только Forward+; проход есть, только если в кадре есть хоть одна система с флагом.
* `RS.particles_set_screen_space_collision(particles, enabled)`.

```gdscript
$Rain.local_coords = false
$Rain.process_material.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
$Rain.collision_screen_space = true   # draw_pass: прозрачный материал
```

### Проверка

* doctest `[Mariner][E22]` (1): свойство, вызов сервера.
* `mariner/tests/e22/particles_depth.gd` (lavapipe): палуба, ящик (верх на 1 м), стена, три струи прозрачных частиц:
  * без флага (сток) все три проваливаются (≈ −8 м);
  * с флагом: над палубой — нижняя частица на 0,01 м, над ящиком — на 0,97 м (лежат на нём), за стеной (пол не виден)
    — падают дальше (−8,1 м).

  ```
  godot --path mariner/tests/e22 --rendering-driver vulkan -s particles_depth.gd   # «pd_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E22]` (93/93 Mariner).
2. `mariner/tests/e22/particles_depth.gd` — «pd_check ok».
3. Игра: дождь и брызги — `collision_screen_space = true`, материал прозрачный. Смотреть: дождь не проходит сквозь
   палубу и крыши, брызги от волн ложатся на бак; повернуть камеру — частицы за кадром снова «сквозные» (так и должно
   быть). F10 — цена прохода «Particles Screen Collision» (половинное разрешение, должна быть ≲ 0,1 мс).

## Постобработка: GT7, зерно, аберрация, дисторсия, CAS (патч E23, `0036`)

Набор «плёночной» обработки кадра по примеру Spartan: тонмаппер Gran Turismo 7 и эффекты объектива и плёнки в
`CameraAttributes` — для фоторежима, кат-сцен и общего «киношного» вида.

* **`Environment.TONE_MAPPER_GT7`** (`RS.ENV_TONE_MAPPER_GT7`) — тонмаппер Polyphony Digital (SIGGRAPH 2025).
  Тёмные и средние тона почти без изменений (серый 0,18 → 0,179), света плавно уходят в пик экрана; насыщенность и
  оттенок ярких цветов балансируются в ICtCp — очень яркое уходит в белый без сдвига оттенка (у ACES красный огонь
  желтеет). С HDR-выводом пик кривой — реальная яркость экрана. `tonemap_white` не используется.
  Код — перенос `output.hlsl` Spartan (MIT-снимок `cb258a150`) в один GLSL-файл
  `shaders/effects/tonemap_gt7_inc.glsl`, его подключают **Forward+, Mobile и Compatibility**; постоянные кривой
  считаются на ЦП.
* **`CameraAttributes.image_*`** (`RS.camera_attributes_set_image_effects`), Forward+, один вид (не XR):
  * `image_chromatic_aberration` (0–1) — красный к центру, синий наружу пропорционально расстоянию от центра; 1,0 =
    сдвиг 2 % кадра у края. Идея и формула — Spartan (`chromatic_aberration.hlsl`).
  * `image_lens_distortion` (−1…1) — бочка (> 0, кадр слегка приближается, чтобы углы не пустели) / подушка (< 0,
    края обрезаются); радиус с учётом соотношения сторон. Свой код по идее Spartan.
  * `image_film_grain` (0–1), `image_film_grain_size` (1–4 пикс.) — анимированное монохромное зерно, сильнее в
    средних тонах, добавляется к готовому (перцептивному) изображению до дебандинга. Свой код.
  * `image_sharpening` (0–1) — **CAS** (AMD FidelityFX Contrast Adaptive Sharpening, MIT; как в Spartan) по готовому
    кадру после тонмаппинга, SMAA и апскейла: подтягивает мелкую деталь, не трогает ровные места и не даёт
    «ореолов». Полезно с TAA/FSR 2/DLSS, которые мылят. 1,0 = максимум CAS. Не с 2D-MSAA вьюпорта.
  * Аберрация и дисторсия — в проходе тонмаппинга (выборки входа), зерно — там же в конце; CAS — отдельный растровый
    проход «CAS» (копия цели + 3×3).
* `COPYRIGHT.txt`: GT7 — Spartan (MIT), CAS — AMD (MIT).

```gdscript
$WorldEnvironment.environment.tonemap_mode = Environment.TONE_MAPPER_GT7
var attr := CameraAttributesPractical.new()
attr.image_sharpening = 0.4            # с DLSS / FSR 2
attr.image_film_grain = 0.15           # фоторежим, кат-сцены
attr.image_chromatic_aberration = 0.2
attr.image_lens_distortion = 0.05
$Camera3D.attributes = attr
```

### Проверка

* doctest `[Mariner][E23]` (2): перечисления, свойства и пределы, постоянные GT7 на ЦП (PQ 250 кд/м² = 0,6026,
  1000 кд/м² = 0,7518), веса CAS.
* `mariner/tests/e23/post.gd` (lavapipe), ортокамера на квадрат с известными значениями:
  * GT7 против CPU-копии кривой: серые 0,02 … 16 → 0,010 / 0,178 / 0,497 / 0,839 / 1,000 / 1,000 (CPU 0,011 / 0,179 /
    0,498 / 0,835 / 1 / 1), цвета — до сотых; **Forward+, Mobile и Compatibility** (у Mobile сцена ограничена 2,0;
    Compatibility при тонмаппере, как сток с ACES, линеаризует ALBEDO неосвещённого — учтено);
  * дисторсия: линия у края без неё прямая (359,5 / 359,5), бочка — середина дальше угла на 11,5 пикс., подушка —
    наоборот на 15,6;
  * аберрация 1,0: синий − красный = 6,4 пикс. (ожидалось 6,4), зелёный на месте;
  * зерно 0,5: σ 3,7/255, среднее то же, меняется каждый кадр (186/200 пикс.), крупное зерно глаже (корреляция
    соседей 0,25 → 0,83);
  * CAS 1,0: шаг на мягком крае 0,212 → 0,263, ровные места без изменений.

  ```
  godot --path mariner/tests/e23 --rendering-driver vulkan -s post.gd                                   # «post_check ok»
  godot --path mariner/tests/e23 --rendering-driver vulkan --rendering-method mobile -s post.gd -- gt7
  godot --path mariner/tests/e23 --rendering-driver opengl3 --rendering-method gl_compatibility -s post.gd -- gt7
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E23]` (95/95 Mariner).
2. `mariner/tests/e23/post.gd` — «post_check ok» (три запуска выше).
3. Игра: `tonemap_mode = GT7` в окружении — сравнить с текущим (AgX/ACES): закат, огни ночью, белые паруса на солнце.
   `image_sharpening` 0,3–0,5 с DLSS. Фоторежим: зерно, аберрация, дисторсия — ползунками. F10 — проход «CAS».

## Исправление: Compatibility не рисовал 3D (патч `0035`)

Патч E16 (`0029`) прогнал `clang-format` по `drivers/gles3/shaders/scene.glsl`; правило `RemoveSemicolon` в
`.clang-format` Godot убрало `;` после безымянных uniform-блоков (`GlobalShaderUniformData`, блоки ламп и теней) —
все 3D-шейдеры рендерера **Compatibility** перестали компилироваться (Forward+ и Mobile не затронуты). Точки с запятой
возвращены, файл отличается от 4.7.2 только строками E16. В `mariner/test_patches.sh` — новая проверка «GLSL uniform
blocks keep their semicolons»: серия не должна удалять строки `};` из GLSL (на `0029` без исправления — 14 таких).

## ReSTIR DI: сотни ламп с трассированными тенями (патч E20, `0037`)

В Godot у каждой лампы с тенью своя карта теней в атласе, их немного, и стоят они дорого. Ночной порт, палуба с
фонарями, иллюминаторы, отличительные огни флота — это сотни ламп, и почти все они без теней. E20 — **ReSTIR DI**
(перевыборка резервуаров в пространстве и времени): в каждом пикселе один образец света, выбранный из многих
кандидатов и переиспользованный у соседей и из прошлых кадров, с **лучом тени** по сцене E5a; потом денойзер. Цена —
постоянная на пиксель, почти не зависит от числа ламп. Алгоритм — по статье Bitterli и др. 2020, денойзер — по идее
SVGF (Schied и др. 2017); код свой (у Spartan в MIT-снимке ReSTIR PT для GI и денойзер NRD — не MIT, не брали).

* **`Light3D.light_restir`** (omni и spot) — свет лампы в непрозрачном проходе даёт ReSTIR с RT-тенью от всего;
  карта теней ей не нужна (`shadow_enabled` можно выключить).
* **`Environment.restir_enabled`** и параметры:
  * `restir_candidates` (8) — кандидатов на пиксель за кадр среди ламп, достающих до пикселя;
  * `restir_spatial_samples` (3) — соседей для пространственного переиспользования (0 — выкл.);
  * `restir_temporal` (вкл.) — переиспользование из прошлых кадров (репроекция камерой);
  * `restir_denoise` (вкл.) — денойзер.
* Нужно: Forward+ на Vulkan с ray query, `rendering/raytracing/scene_acceleration_structures`,
  `Viewport.raytracing_scene_enabled`, один вид, без 3D MSAA. Иначе лампы рисуются растеризатором, как раньше.
* Как (после prepass глубины, compute, полное внутреннее разрешение):
  1. ЦП: лампы кадра (как буфер ламп растеризатора: энергия × π или физ. единицы, экспозиция, затухание по
     расстоянию) и **сетка списков ламп** по объединению сфер ламп — пиксель выбирает только из ламп своей клетки;
     соответствие индексов ламп между кадрами (по экземпляру).
  2. Кандидаты (RIS) с целевой функцией = яркость света без тени → луч тени выбранного → временное
     переиспользование резервуара той же точки (история — только образцы, найденные в этой точке).
  3. Пространственное переиспользование соседей на той же плоскости с нормировкой Z (без неё много мелких ламп
     темнели на 30 %).
  4. Освещение итоговым образцом с лучом тени: диффуз Burley без альбедо и блик GGX без Френеля + вес Шлика —
     сцена умножает на свой f0/f90 и `energy_compensation`, как для своих ламп.
  5. Денойзер: накопление по кадрам с моментами яркости, 4 прохода à-trous с остановкой на плоскостях, нормалях и
     перепадах яркости относительно дисперсии.
* Прозрачное (стекло, вода) и `render_mode opaque_late` (вода E4) получают эти лампы от растеризатора, без тени.
  Отрицательные лампы — растеризатором. Не учитываются: слои `light_cull_mask`, `light_size` в блике, пользовательская
  `light()`. Объёмный туман — как раньше (лампы в кластерах остаются).

```gdscript
$WorldEnvironment.environment.restir_enabled = true
get_viewport().raytracing_scene_enabled = true
for lamp in get_tree().get_nodes_in_group("deck_lights"):
	lamp.light_restir = true
	lamp.shadow_enabled = false   # тень теперь трассируется
```

### Проверка

* doctest `[Mariner][E20]` (2): свойства и пределы; сетка ламп (каждая лампа, достающая до точки, есть в её клетке,
  далёкие — нет; вне всех ламп — ничего), соответствие ламп между кадрами.
* `mariner/tests/e20/restir.gd` (lavapipe с ray query, HDR-вьюпорт): белый пол сверху, лампа A у ящика, 150 мелких
  ламп, лампа C без флага, прожектор; эталон — тот же кадр с ReSTIR выкл. (растеризатор, без теней):
  * где ничего не мешает — как растеризатор: лампа A 0,1495 / 0,1504, 150 ламп 0,886 / 0,897, прожектор в центре и
    у края конуса 0,292 / 0,298 и 0,0700 / 0,0701;
  * за ящиком от лампы A — 0,0000 (растеризатор без теней — 0,058);
  * лампа C без флага — та же (0,2935);
  * шум соседних пикселей 0,306 → 0,026 с денойзером (в 12 раз);
  * глянцевый пол: диэлектрик −5 %, металл −6 % в среднем, пятно блика −5/−10 % (пик сглаживает денойзер);
  * сдвиг камеры (3 кадра) — 0,876 / 0,894; лампа переехала на 4 м — на новом месте 0,696 / 0,708, на старом пусто.
  * отдельно по режимам (без временного / без пространственного / оба) — в пределах 2,3 %.

  ```
  godot --path mariner/tests/e20 --rendering-driver vulkan -s restir.gd   # «restir_check ok»
  ```

* В `mariner/test_patches.sh` — проверка `glsl_blocks_check.py`: каждый блок `uniform`/`buffer`/`struct` в GLSL серии
  кончается на `;` (clang-format с `RemoveSemicolon` срезает его у безымянных блоков — так сломался 0029, и в E20
  поймано до коммита). GLSL форматтером не трогать.

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E20]` (97/97 Mariner).
2. `mariner/tests/e20/restir.gd` — «restir_check ok» (нужна RTX 2070 — ray query на Vulkan).
3. Игра: ночной порт / палуба — фонари `light_restir = true`, `shadow_enabled = false`; окружение
   `restir_enabled`. Смотреть: тени от снастей, надстройки и людей от каждого фонаря; шум в движении (камера на качке);
   F10 — цена прохода «ReSTIR DI» (на lavapipe не мерить; на 2070 — первый замер, от него решаем E20b).

## AMD FSR 3.1: апскейлер (патч E24a, `0038`)

FSR 2.2 у Godot давно не обновлялся; у FSR 3.1 меньше шлейфа за движущимся, меньше мерцания тонких деталей (снасти,
леера, сетки) и частиц на дисокклюзиях. E24a — **апскейлер FSR 3.1.4** из FidelityFX SDK 1.1.4 (AMD, MIT) как новый
режим масштабирования; работает на любой видеокарте с Vulkan / D3D12 (Forward+). Генерация кадров FSR 3 — следующий
шаг (E24b). XeSS не берём: закрытые бинарники Intel, не MIT.

* **`Viewport.SCALING_3D_MODE_FSR3`** (`= 7`, «FSR 3.1 (Slow)» в списке режимов вьюпорта и в
  `rendering/scaling_3d/mode`). Масштаб — `scaling_3d_scale`: 0,67 Quality, 0,59 Balanced, 0,5 Performance,
  0,33 Ultra Performance, 1,0 — native AA. Резкость — `fsr_sharpness` (как у FSR 2; 2,0 — без прохода RCAS).
  Входы те же, что у FSR 2: цвет HDR, глубина (обратная), векторы движения (в т. ч. E1 для моря), реактивная маска,
  экспозиция при автоэкспозиции, матрица репроекции для пикселей без векторов. TAA выключается, как для FSR 2 / DLSS.
* Mobile / Compatibility — предупреждение и билинейное масштабирование. Шейдеры (10 проходов) компилируются при
  первом включении режима, не при старте.
* Как устроено:
  * `thirdparty/amd-fsr3` — библиотека и GLSL-проходы из SDK как есть + два патча: `0001-build-fixes` (плоские
    include, без `windows.h`, C++-связывание, размер контекста под 4-байтный `wchar_t`, один `#include` FSR1 в RCAS —
    сборщик шейдеров Godot вставляет файл только по первому `#include`) и `0002-godot-fsr3-options` (матрица
    репроекции в константах для пикселей без векторов движения, ограничение реактивной маски 0,9 — как в FSR 2,
    формат `rgba16f` у истории яркости — в SDK объявлен `rgba8` при текстуре R16G16B16A16F).
  * `effects/fsr3_upscaler.cpp` — свой бэкенд `FfxInterface` поверх RenderingDevice (ресурсы, константы, конвейеры,
    задания clear/copy/compute). Библиотека собирается внутри `namespace FFX3` в этом же файле (имена совпадают с
    FSR 2), файл вне SCU-пакетов. Общие поверхности FSR 3.1 (расширенные глубина/векторы, восстановленная прошлая
    глубина) создаёт контекст. Таблицы привязок проходов написаны руками и сверяются с таблицами библиотеки в
    doctest.
* Попутно: убраны предупреждения компилятора в коде E20 (`render_restir.cpp`, затенение `rb`).

```gdscript
get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR3
get_viewport().scaling_3d_scale = 0.67   # Quality
```

### Проверка

* doctest `[Mariner][E24a]` (2): режим 7 в `Viewport` и `RenderingServer`, тип «временной», подсказка свойства;
  версия SDK 1.1.4; длина последовательности джиттера (8, 18, 32 — как у вьюпорта); все имена привязок проходов
  известны библиотеке (поймал `rw_output_autocomposition` — устаревший в библиотеке, в GLSL есть: привязан к
  заглушке). Тест E2 (DLSS) обновлён: `SCALING_3D_MODE_MAX` = 8.
* `mariner/tests/e24/fsr3.gd` (lavapipe, 480×270, шахматный пол под острым углом, ящики, красный куб едет):
  * статика, масштаб 0,6, отличие от native (без AA): билинейное 0,0597, FSR 2 0,0353, **FSR 3.1 0,0412**;
    яркость 0,3562 / 0,3521; от кадра к кадру 0,0013 (джиттер не виден); муара на полу нет;
  * без резкости — 0,0465, яркость та же;
  * движущийся куб: «след» за ним как у native (98,5 / 100,6; FSR 2 — 94,1), сам куб весь (914 / 905);
  * автоэкспозиция (вход экспозиции): 0,4885 против 0,5081 у билинейного (−3,9 %).
  * Mobile и Compatibility с режимом 7 — предупреждение, кадр рисуется.

  ```
  godot --path mariner/tests/e24 --rendering-driver vulkan -s fsr3.gd   # «fsr3_check ok»
  ```

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E24a]` (99/99 Mariner). Сборка MSVC: файл
   `fsr3_upscaler.cpp` включает библиотеку FSR 3 — если MSVC выдаст ошибки в `thirdparty/amd-fsr3`, прислать лог.
2. `mariner/tests/e24/fsr3.gd` — «fsr3_check ok».
3. Игра: режим 7 вместо FSR 2 при 0,67 и 0,5 — море в движении (шлейф пены и бликов), снасти и леера на качке
   (мерцание), брызги/дождь; F10 — цена прохода «FSR 3.1» против «FSR2». Сравнить с DLSS на 2070.

## AMD FSR 3: генерация кадров (патч E24b, `0039`)

Вторая половина E24: **генерация кадров FSR 3** (FidelityFX SDK 1.1.4, MIT: оптический поток 1.1.2 + интерполяция
кадров 1.1.3). Между двумя отрисованными кадрами показывается промежуточный: 40 отрисованных кадров/с — 80 на экране
(задержка ввода — как у 40). В отличие от DLSS-G (E3) работает на любой видеокарте с Vulkan.

* Включается тем же **`Viewport.frame_generation`**, что DLSS-G, но в режиме **`SCALING_3D_MODE_FSR3`** (E24a):
  движок сам выбирает FSR 3 FG. Только окно игры (корневой вьюпорт или вьюпорт, выводимый на экран), Forward+,
  **драйвер Vulkan или D3D12** (D3D12 — с патча E24c `0080`; на Metal — предупреждение один раз, генерация выключена).
* **С V-Sync.** Сгенерированный кадр показывается прямо перед отрисованным, темп держит режим показа: при V-Sync каждый
  показывается один период развёртки (60 Гц: игра 30 → экран 60). Без V-Sync сгенерированный кадр почти не виден.
* Как устроено:
  1. Как в E3: после 3D, до 2D — копия кадра **без интерфейса** (тем же блитом, что на экран, RGBA16F размера окна).
  2. При выводе на экран: копия **готового** кадра (с интерфейсом); **оптический поток** по кадру без интерфейса;
     **интерполяция** между прошлым и текущим кадром по векторам движения и глубине апскейлера FSR 3.1 этого же кадра
     (его общие поверхности) и оптическому потоку; интерфейс текущего кадра кладётся поверх.
  3. RenderingDevice берёт **второе изображение swap chain** (`screen_prepare_extra_for_drawing()`), рисует в него
     сгенерированный кадр (`draw_list_begin_for_screen_extra()`), драйвер Vulkan показывает его **перед** кадром
     (`command_queue_execute_and_present`). Swap chain на время генерации получает одно изображение больше; если
     свободного нет 100 мс — этот кадр без генерации.
* Бэкенд `FfxInterface` (E24a) вынесен в `effects/ffx3_backend.{h,cpp}` и общий для всех компонентов FidelityFX
  (буферы, свои сэмплеры, мипы пирамид). Свой swap chain SDK (`FrameInterpolationSwapchainVK`) не используется — он
  подменяет весь swap chain, Godot показывает кадр сам.
* Для игры и тестов: `RenderingServer.get_frame_generation_presented_count(window)` (сколько сгенерированных кадров
  показано) и `get_frame_generation_output_texture(window)` (последний сгенерированный кадр, для отладки).
* Попутно: предупреждение компилятора в коде E13 (затенённая переменная).

```gdscript
get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR3
get_viewport().scaling_3d_scale = 0.67
get_viewport().frame_generation = true
DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
```

### Проверка

* doctest `[Mariner][E24b]`: версии компонентов (интерполяция 1.1.3, поток 1.1.2), все привязки проходов известны
  библиотеке, формат RGBA16F, методы RenderingServer.
* `mariner/tests/e24/fg.gd` (lavapipe, окно 1152×648 под xvfb, белый куб едет на 0,05 м за кадр, зелёная надпись):
  * выключено — 0 сгенерированных кадров; включено — 30 показано на 30 отрисованных;
  * центр куба: прошлый кадр 634,0, текущий 641,0, **сгенерированный 637,5** (ровно посередине), площадь и яркость те
    же; надпись (интерфейс) — в сгенерированном кадре (782 пикс.);
  * куб остановился — сгенерированный = отрисованному (640,9 / 640,9, 3327 пикс.);
  * снова выключено — генерации нет.
  * со слоем проверки Vulkan (Khronos validation 1.3.275) — ни одного сообщения; `fsr3.gd` (E24a) — тоже.

  ```
  godot --path mariner/tests/e24 --rendering-driver vulkan -s fg.gd   # «fg_check ok»
  ```

* `mariner/fsr3/*.py` — скрипты переноса SDK: `vendor_fsr3.py` (копия), `fix_fsr3.py` (патч 0001),
  `godot_options_fsr3.py` (патч 0002), `gen_layouts.py` (таблицы привязок из GLSL).

### Проверка на ПК

1. `build_windows.bat tests` — проходят `[Mariner][E24a]`, `[Mariner][E24b]` (100/100 Mariner).
2. `mariner/tests/e24/fg.gd` с `--rendering-driver vulkan` — «fg_check ok».
3. Игра на Vulkan: режим 7, масштаб 0,67, `frame_generation = true`, V-Sync вкл. Смотреть: плавность на качке и
   поворотах камеры, края снастей и надстройки при повороте (ореолы), интерфейс без дрожания, счётчик
   `get_frame_generation_presented_count` растёт на 1 за кадр. F10 — цена «FSR3 Frame Generation». Сравнить с DLSS-G.
4. Если есть заметные артефакты на воде (она прозрачная и без векторов движения в части пикселей) — сообщить: тогда
   E24c (маска воды для интерполяции).

## Исправление: объект пропадал, если RD-текстуру под его текстурой удалили (патч `0040`)

Найдено замером на ПК (05.11): после смены размера 3D-буфера на паузе море пропадало, в логе — «Texture (binding: 5,
index 0) is not a valid texture», «Parameter "us" is null» и тысячи «Uniforms were never supplied for set (3)»; при
перепривязке — «Attempted to free invalid ID».

* Причина в движке: текстура из `texture_rd_create()` (`Texture2DRD` и подобные) — вид на RD-текстуру скрипта. Скрипт
  удалил RD-текстуру раньше, чем отвязал её (у нас — `rt_reflect_effect.gd`, цель отражений при смене размера), вид
  удалился вместе с ней, набор uniform материала не создавался — материал не рисовался ни в одном кадре, и новая
  привязка его не возвращала (недостающий набор никто не сбрасывал), а замена пыталась удалить уже удалённый вид.
* Теперь материал подставляет вид на текстуру по умолчанию (предупреждение с именем uniform: «Shader uniform '…' uses a
  texture whose RenderingDevice texture was freed while still in use») и рисуется; новая привязка удаляет этот вид,
  набор uniform пересоздаётся с новой текстурой. `texture_replace()` удаляет старые RD-текстуры, только если они ещё
  есть (как уже делал `Texture::cleanup()`).
* Игре: в `rt_reflect_effect.gd` старая текстура больше не удаляется, пока вода её держит (`bound_out`, ставит
  `Main._rt_reflect_tick`) — на паузе вода не теряет отражения и предупреждения нет.

### Проверка

* `mariner/tests/fixes_e2e/freed_rd_texture.gd` (lavapipe): красная RD-текстура → после её удаления объект рисуется
  белым (по умолчанию), одно предупреждение, ни одной ошибки → после привязки зелёной — зелёный. Без исправления: объект
  пропадает (цвет фона), 10 ошибок «Uniforms were never supplied», при перепривязке — «Attempted to free invalid ID»,
  зелёный не появляется.

  ```
  godot --path mariner/tests/fixes_e2e --rendering-driver vulkan -s freed_rd_texture.gd   # «freed_rd_texture_check ok»
  ```

* Прежние e2e (GTAO, пост, FSR 3.1, FG, motion blur, блики, кэш теней, instance uniforms, DDGI, ReSTIR, море в DDGI) —
  зелёные; doctest Mariner 100/100.

## Трассированные тени солнца и луны (патч E20b, `0041`)

Продолжение E20 (ReSTIR DI): **`Light3D.light_restir` у `DirectionalLight3D`** (с `shadow_enabled`; до двух — солнце и
луна) при `Environment.restir_enabled`. Свет остаётся растеризованным, но тень в непрозрачном проходе — **трассированная**
вместо карт теней:

* **на любом расстоянии** — без `directional_shadow_max_distance` и каскадов (дальние суда, берег, мачты на горизонте);
* **с полутенью по размеру диска** (`light_angular_distance`): у основания предмета тень резкая, от далёкого — мягкая
  (contact hardening), как в жизни; без «акне» и полос каскадов.

Как устроено (код свой):

1. Проход `PASS_SHADOW` в `restir_di.glsl`: на пиксель и свет — один луч к случайной точке диска светила, видимость и
   расстояние до ближайшего заслоняющего.
2. `rt_shadow_denoise.glsl` — временное накопление на той же поверхности; история зажимается в диапазон текущих лучей
   вокруг (5×5), поэтому движущееся солнце и качающееся судно не тянут «хвост», а полутень копится; затем
   пространственный фильтр **шириной с полутень** на экране (расстояние до заслоняющего × тангенс углового радиуса /
   размер пикселя — идея PCSS, применённая к шумоподавлению), с остановкой на других плоскостях и нормалях.
3. `LightStorage` помечает такой свет (`contact_shadow_params.y` = канал маски), шейдер сцены берёт маску
   `restir_shadow_mask` (binding 52) в непрозрачном проходе с ReSTIR. Поздний непрозрачный проход (вода E4) — тоже
   трассированные, патч E20c ниже; прозрачные материалы — по-прежнему по картам теней.

```gdscript
var env := get_viewport().find_world_3d().environment
env.restir_enabled = true          # нужен Viewport.raytracing_scene_enabled (Vulkan, ray query)
$Sun.light_restir = true           # $Sun.shadow_enabled = true; light_angular_distance = 0.5 у настоящего солнца
```

### Проверка

* doctest `[Mariner][E20b]`: раскладка `ShadowParams` (std140, 64 байта), номер прохода, два канала, свойство у
  `DirectionalLight3D`.
* `mariner/tests/e20/sun_shadow.gd` (lavapipe, столб 0,2 × 4 м, солнце под 45°, угловой размер 4°):
  * у основания: тень шириной со столб, полностью тёмная, сигма 0,060 м (по физике 0,060);
  * у вершины: сигма 0,110 м (по физике 0,118), самое тёмное 0,61 (0,56) — та же суммарная тень, но мягче;
  * `directional_shadow_max_distance` = 3 м при камере в 8 м: карты — тени нет, трассированная — есть (0,20 м);
  * шум в полутени 0,013, изменение между кадрами 0,003; солнце повернули — за 20 кадров старая тень ушла, новая на месте;
  * выключено — карты теней как раньше; слой проверки Vulkan — без сообщений.

  ```
  godot --path mariner/tests/e20 --rendering-driver vulkan -s sun_shadow.gd   # «sun_shadow_check ok»
  ```

* Прежние e2e (ReSTIR, DDGI, каналы, контактные тени, тень судна, цветные тени, кэш теней) — зелёные; doctest 101/101.

## Трассированные тени солнца на воде (патч E20c, `0042`)

Море (и любой материал с `render_mode opaque_late`, E4) не попадает в предпроход глубины, поэтому маска E20b для него
пуста, и вода брала тень солнца из карт теней — с границей `directional_shadow_max_distance`, «акне» и полосами
каскадов. Теперь и вода получает **трассированную** тень:

* у позднего прохода свой предпроход глубины (+ нормали); сразу после него `RenderRestirDI::update_late_shadows()`
  ещё раз пускает лучи — только для пикселей, где глубина изменилась против копии до позднего прохода
  (`opaque_late_depth`), то есть по воде; свои поверхности, история и тот же фильтр по ширине полутени;
* маска `restir.shadow_late_mask` подключается в позднем проходе (binding 52), новый флаг экранных эффектов
  `USE_RT_SHADOW` (бит 7) ставят оба прохода, шейдер сцены берёт маску по нему;
* для игры ничего не меняется: включается тем же `light_restir` у солнца при `restir_enabled`.

### Проверка

* doctest `[Mariner][E20c]`: состояние позднего прохода (нет маски — карты теней; своя история).
* `mariner/tests/e20/sun_shadow.gd`, новый шаг: плоскость 0,3 м над полом в позднем проходе, дальность теней 3 м при
  камере в 8 м — карты: тени на ней нет; трассированная: 0,198 м тени (столб 0,2 м), сигма 0,104 м (по физике 0,103).
  Остальные шаги — как в E20b; слой проверки Vulkan — без сообщений.
* Прежние e2e (ReSTIR, DDGI, контактные тени, GTAO, пост, FSR 3.1, освобождённая RD-текстура) — зелёные; doctest
  102/102.

## Трассированные тени только за каскадами карт теней (патч E20d, `0043`)

В E20b трассированная тень **заменяет** карты теней. Это верно, когда всё, что отбрасывает тень, лежит в RT-сцене
(судно, порт). В открытом мире ближние тени дают объекты, которых в RT-сцене нет: лес и трава — indirect MultiMesh
(их экземпляры пишет compute), рельеф CDLOD и море смещаются в вершинном шейдере, растения гнутся кривизной планеты.
С заменой у них пропали бы тени. Новый режим света:

* `DirectionalLight3D.restir_shadow_mode`: `RESTIR_SHADOW_REPLACE` (как E20b, по умолчанию) или
  `RESTIR_SHADOW_BEYOND_SHADOW_MAPS` — вблизи карты теней, на участке, где они гаснут (`directional_shadow_fade_start`
  … `max_distance`), и дальше — трассированная тень: `тень = min(карты, mix(1, лучи, гашение))`;
  `RenderingServer.light_directional_set_restir_shadow_mode(light, 0 | 1)`;
* так горы (лучам — грубый заместитель рельефа, `raytracing_mode = Only`) дают тени на любом расстоянии, а лес и
  трава вблизи — свои тени из карт;
* непрозрачный и поздний (вода) проходы — одинаково; режим передаётся в `contact_shadow_params.z` света.

Используется стендом terrain (`TerraRtProxy`, строка «Тени гор лучами»).

### Проверка

* doctest `[Mariner][E20d]`: свойство, константы, метод RenderingServer.
* `mariner/tests/e20/sun_shadow.gd`, новый шаг: ящик вне RT-сцены (`raytracing_mode` = Disabled, как лес на GPU) — в
  режиме замены тени нет (−0,05), в режиме «за каскадами» — тень из карт (1,00); ближние тени = картам теней
  (отличие 0,0000); при дальности карт 3 м — тень столба трассированная (0,198 м против 0,203 у замены), у ящика вне
  RT-сцены тени там нет. Остальные шаги — как в E20b/E20c; doctest 103/103; серия 0001–0043.

## Статика на GPU (патч E25a, `0044`)

Отдельный путь для карт с множеством неподвижных объектов (камни, постройки, реквизит порта). Обычный путь Godot
каждый кадр на ЦП отбирает, сортирует и выгружает каждый экземпляр; здесь ЦП работает с пачками, а экземпляры
отбирает GPU.

```gdscript
$Rock.gpu_static = true            # GeometryInstance3D, свойство в инспекторе
RenderingServer.instance_geometry_set_gpu_static(instance_rid, true)
```

* **Пачки.** Сервер сам собирает такие экземпляры сцены (scenario) в пачки по всему, что рисуется на экземпляр:
  сетка, material_override / overlay, материалы поверхностей, слои, отбрасывание теней, флаги GI, LOD bias,
  сортировка, режим RT и кэша теней. Пачка — внутренний indirect MultiMesh со своим экземпляром в сцене. Экземпляр
  из пачки выходит из массивов отбора, из индекса геометрии и из пар со светом: ЦП его больше не перебирает.
* **Отбор на GPU.** Новый `RenderingServer.multimesh_set_indirect_view_culling` — перед предпроходом глубины
  compute (тот же, что у E14b) копирует экземпляры внутри боковых плоскостей камеры в свою секцию со своими командами;
  её рисуют все проходы камеры (предпроход, непрозрачный, векторы движения, поздний, прозрачный). Тени — секции E14b
  по каскадам. Несколько вьюпортов за кадр — по очереди в тех же буферах.
* **Правки.** Сдвиг, удаление, скрытие, другой материал — экземпляр переходит в нужную пачку, пачка пересобирается
  после обработки изменённых экземпляров кадра (данные пачки выгружаются целиком: путь для редко меняющегося).
  Выбор мышью в редакторе и `instances_cull_aabb / ray / convex` находят экземпляры пачек (свой индекс только для
  запросов).
* **Не в пачку** (рисуются как обычно): скелет, blend shapes, instance-параметры шейдера (`instance uniform`),
  дальность видимости с затуханием или зависимостями (без затухания — в пачку, E25c), `transparency`, запечённый лайтмап, отражение (отрицательный масштаб).
  `GeometryInstance3D.is_gpu_static_active()` — в пачке ли; `RenderingServer.scenario_get_gpu_static_info(scenario)`
  — `batches`, `instances`, `multimeshes`.
* **Пока нет:** экземпляры пачек не в RT-сцене (indirect MultiMesh из неё исключён); отсечение закрытого — E25b, LOD сетки и дальность
  видимости по экземпляру — E25c (ниже); дальней плоскости камеры в отборе нет. Только Forward+.
* Заодно исправлено (E14b): при смене сетки у MultiMesh секции теней не пересоздавались — у сетки с бо́льшим числом
  поверхностей команды писались за край буфера.

### Проверка

* doctest `[Mariner][E25a]` (3): API; боковые плоскости перспективы — впереди и внутри остаётся, сбоку и позади
  отбрасывается (с запасом на радиус), в пространстве MultiMesh.
* `mariner/tests/e25/gpu_static.gd` (lavapipe): сетка 24×24 ящиков и цилиндров на полу, солнце с тенями — обычный путь
  и пачки: **2 пачки на 576 экземпляров**, кадр **совпадает попиксельно** (тени тоже); ЦП отбирает **3 объекта вместо
  577** (тени: **10 вместо 1013**), вызовов отрисовки не больше; при виде на часть сетки камера рисует **298** из 576
  (проверка на ЦП по рамкам — 294); другой ракурс — совпадает; правки (сдвиг, скрытие, удаление, красный материал на
  ящике и цилиндре → 4 пачки) — совпадают с обычным путём; выбор лучом находит экземпляр пачки; прозрачность и
  instance-параметр — вне пачки; выключение — пачек не остаётся. Слой проверки Vulkan — без сообщений. Прежние
  e2e E14b (`msc_check ok`) и утечки MultiMesh — зелёные; doctest 106/106; серия 0001–0044.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — `[Mariner][E25a]` (106/106 Mariner).
2. `godot --path mariner/tests/e25 --rendering-driver vulkan -s gpu_static.gd` — «gpu_static_check ok».
3. В своей сцене: включить `gpu_static` у множества одинаковых объектов, сравнить «Objects» и время ЦП в
   мониторе/профайлере до и после.

## Отсечение закрытого на GPU для статики (патч E25b, `0045`)

Пачки E25a (и любой indirect MultiMesh с `multimesh_set_indirect_view_culling`) теперь отбрасывают и экземпляры,
закрытые другими объектами, — каждый по отдельности, прямо в compute отбора камеры. Включать отдельно не нужно:
работает, когда вьюпорт и так отсекает закрытое.

* **Чем проверяется.** Та же пирамида глубины, по которой ЦП отсекает остальные экземпляры
  (`RendererSceneOcclusionCull::HZBuffer`): растр окклюдеров (`OccluderInstance3D` + `Viewport.use_occlusion_culling`)
  или перепроецированная глубина прошлых кадров (`Viewport.use_hiz_occlusion_culling`, E13). `RendererSceneCull`
  передаёт её рендеру вместе с камерой (только для камер, не для зондов отражений); рендер выгружает пирамиду и для
  каждой секции — вид из пространства MultiMesh и рамку сетки.
* **Тест** — перенос `HZBuffer::_is_occluded()`: 8 углов рамки экземпляра в пространство вида; касается ближней
  плоскости — видим; ближайшее расстояние — до рамки экземпляра в пространстве вида (консервативно, обычно чуть
  точнее мировой рамки ЦП); прямоугольник на экране, мип по размеру, не больше 512 выборок; закрыт, если ни один
  тексел не дальше.
* **Таймеры окклюзии** (`rendering/occlusion_culling/jitter_projection`): как на ЦП — увиденный экземпляр остаётся
  видимым 9 кадров (на экземпляр, буфер у MultiMesh), чтобы дрожащий растр не давал мерцания.
* **`ignore_occlusion_culling`** теперь доходит до геометрии рендера; в пачках E25a такие экземпляры — в своей пачке,
  её закрытое не отсекается.
* Тени — без отсечения закрытого (как и на ЦП). Только Forward+, один вид (не XR).

### Проверка

* doctest `[Mariner][E25b]` (2): раскладка пирамиды для GPU (мипы подряд, смещения, предел 24 мипа даже для 8192²);
  флаг `ignore_occlusion_culling` у геометрии рендера.
* `mariner/tests/e25/gpu_occlusion.gd` (lavapipe): 576 ящиков за стеной 12×6 м с окклюдером, крайние столбцы видны
  сбоку. Перед стеной пачка рисует **65 из 564** в кадре (обычный путь ЦП оставляет 70), кадр **совпадает
  попиксельно**; камера над стеной — **576 из 576**; обратно за стену — снова 65; 96 скрытых с
  `ignore_occlusion_culling` — своя пачка, рисуются все 96; без окклюдеров, с глубиной прошлых кадров (E13) —
  **46**, кадр совпадает. Слой проверки Vulkan — без сообщений. E25a `gpu_static_check ok`, E14b `msc_check ok`,
  `mm_check ok`, E13 `hiz_check ok`; doctest 108/108; серия 0001–0045.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — `[Mariner][E25b]` (108/108 Mariner).
2. `godot --path mariner/tests/e25 --rendering-driver vulkan -s gpu_occlusion.gd` — «gpu_occlusion_check ok».

## LOD сетки и дальность видимости по экземпляру на GPU (патч E25c, `0046`)

Пачки E25a теперь выбирают уровень LOD сетки и применяют дальность видимости для каждого экземпляра — как обычный путь
для отдельного MeshInstance3D, и для камеры, и для теней.

* **LOD.** Порог LOD у Godot — «длина ребра × масштаб × lod_bias / (расстояние × множитель) ≤ порог». На ЦП для
  каждой сетки собираются точки переключения всех поверхностей (в «расстоянии / масштаб»), между ними — корзины
  (до 8). Compute отбора считает для экземпляра расстояние от камеры до его рамки в мире и наибольший масштаб и кладёт
  его в свою корзину; рисование — по вызову на корзину и поверхность, со своим индексным буфером LOD и числом индексов
  в команде. Тени — так же, расстояние от камеры (как у стокового пути). Ортокамера — расстояние 1, как в Godot.
* **Дальность видимости** без затухания (`visibility_range_fade_mode = Disabled`) больше не выводит из пачки:
  попадает в ключ пачки, отсекается в compute по расстоянию от камеры до центра рамки, с гистерезисом по полям, как
  `_visibility_range_check()` (состояние — на экземпляр, общее для камеры и теней). Вне дальности — и тень не
  отбрасывает. Затухание (Self / Dependencies) и `visibility_parent` (HLOD) — по-прежнему не в пачку. Только Forward+
  (на других рендерерах такие экземпляры в пачку не идут).
* **Исправлена ошибка (сток):** indirect MultiMesh выбирал LOD на ЦП по рамке всего MultiMesh, но рисовал командой с
  числом индексов полной сетки — индексный буфер LOD читался за краем. Теперь indirect MultiMesh без отбора на GPU
  рисуется полной сеткой (Forward+ и Mobile).
* Ограничения: тени точечных ламп в режиме dual paraboloid и XR — без отбора (полная сетка, без дальности); гистерезис
  дальности общий для всех вьюпортов.

### Проверка

* doctest `[Mariner][E25c]` (1) и дополнение `[Mariner][E25b]`: раскладка данных секции (528 байт), строки
  преобразований и рамка; дальность у геометрии рендера.
* `mariner/tests/e25/gpu_lod.gd` (lavapipe): 200 ящиков, LOD — только верхняя грань, солнце с тенями. Обычный путь и
  пачка: с LOD — кадр **совпадает попиксельно** (тени тоже), LOD в кадре используется (без него кадр другой), пачка
  рисует **53 полных + 146 LOD**; LOD выкл. — совпадает. Дальность 30 м (поле 2 м): все 200 в одной пачке, кадр
  совпадает (тени тоже), рисуются **50**; затухание Self — не в пачку. indirect MultiMesh вдали с порогом LOD 50 —
  рисуется целиком (как без LOD). Слой проверки Vulkan — без сообщений. E25a/E25b/E14b/E13/MultiMesh — зелёные;
  doctest 109/109; серия 0001–0046.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — `[Mariner][E25c]` (109/109 Mariner).
2. `godot --path mariner/tests/e25 --rendering-driver vulkan -s gpu_lod.gd` — «gpu_lod_check ok».

## GTAO с учётом толщины, цветокоррекция, материалы CoD WWII (патч F1 F3 M1–M3, `0047`)

Первая очередь из плана по Filament и докладу «Material Advances in Call of Duty: WWII» (Chan 2018; проектный документ
`materials_wwii_plan.md`). Код Filament (Apache 2.0) не брали: он использован только как список возможностей, всё
написано по опубликованным методам.

### F1. GTAO с учётом толщины — `Environment.ssao_gtao_thickness`

* Классический GTAO (E18) считает всё на экране бесконечно толстым: ствол, столб, ветка закрывают от неба стену или
  землю за собой — вокруг тонких предметов тёмный ореол, листва сереет.
* Теперь — битовая маска видимости (Therrien, Levesque, Gilet 2023, «Screen Space Indirect Lighting with Visibility
  Bitmask»). Полусфера среза делится на 32 сектора, сектора весятся как в GTAO (проекция телесного угла). Каждый
  отсчёт закрывает только сектора между своей передней гранью и гранью, сдвинутой от камеры на толщину. С
  расстоянием отсчёт «тоньшает» (вместо обычного затухания GTAO). Изогнутая нормаль считается по открытым секторам.
* `ssao_gtao_thickness`, м, по умолчанию **0.5**; `0` — прежний GTAO по горизонтам.
  `RS.environment_set_ssao_gtao(env, enable, bent_normals, thickness = 0.5)` — старый вызов из трёх аргументов
  работает.
* Шум кадра к кадру — примерно в 1.7 раза больше, чем у GTAO по горизонтам; накопление E18 его гасит.

### F3. Цветокоррекция — `Environment.color_grading_*` (Forward+)

Применяется в линейном свете после экспозиции и до тонмаппера, в таком порядке:

1. **Баланс белого:** `color_grading_temperature` (К, по умолчанию 6500 — без изменений) и `color_grading_tint`
   (−1…1, плюс — пурпурнее). Работает как баланс белого на камере: 3200 К делает дневной свет синим, 10000 К —
   тёплым. Хроматическая адаптация CAT02 от точки на планковском локусе. Яркость белого сохраняется.
2. **Тени / середина / света:** `color_grading_shadows`, `_midtones`, `_highlights` — множители цвета (выбираются
   в sRGB). Веса считаются по яркости: `color_grading_tonal_ranges` = (0, 0.333, 0.55, 1) — тени гаснут на x…y,
   света появляются на z…w.
3. **ASC CDL** в ACEScct: `color_grading_slope`, `_offset`, `_power` (Vector3) и `color_grading_saturation`.
4. После тонмаппера — **удержание цвета в гамме**, `color_grading_gamut_mapping` (по умолчанию вкл.):
   * отрицательные каналы сводятся к серому той же яркости;
   * цвет, у которого канал выше максимума вывода, уменьшается целиком.

   Без этого каждый канал обрезается отдельно и сдвигается тон: пересвеченный оранжевый становится жёлтым.

Подробности:

* Параметры передаются в шейдер тонмаппинга через uniform-буфер (set 3, binding 1).
* `RS.environment_set_color_grading(...)`.
* Свойства `adjustment_*` по-прежнему применяются после цветокоррекции.
* Mobile и Compatibility цветокоррекцию игнорируют.

### M1–M3. Материалы — настройки проекта `rendering/shading/overrides/*`

Все три по умолчанию **включены**; читаются при запуске. Работают в Forward+ и Mobile.

* **M1 `multiscatter_diffuse`** — вместо Burley используется диффуз с многократным рассеянием, подгонка Chan 2018
  (слайды 90–94) к модели диффузных микрограней Heitz 2016:
  * шероховатое — свет площе, на скользящих углах подсвечивается в сторону источника (бетон, земля, камень, кора);
  * гладкое — затемнение к силуэту, как у Burley.

  Глянец берётся из α = roughness² (параметризация доклада). Действует на прямой свет. С
  `force_lambert_over_burley` (Mobile по умолчанию) не применяется.
* **M2 `micro_shadowing`** — AO материала затеняет и прямой свет под скользящими углами. Впадина с AO считается
  конусом вокруг нормали, cos = √(1 − AO); свет вне конуса гаснет квадратично. Берётся только AO самого материала
  (не SSAO/GTAO).
* **M3 `multi_bounce_ao`** — поправка на переотражения по альбедо (Jimenez 2016) теперь действует для любой AO, а не
  только для GTAO. Снег, песок и светлая краска не сереют в складках.

### Проверка

* doctest `[Mariner][F1]`, `[F3]` ×2, `[M1-M3]` — свойства и их значения по умолчанию, вызовы сервера; матрица
  баланса белого:
  * 6500 К — единичная;
  * 3200 К — синее;
  * 10000 К — теплее;
  * плюс к оттенку — пурпурнее;
  * яркость белого сохраняется.

  Mariner 113/113. В `test_patches.sh` теги патчей теперь E/F/M.
* `mariner/tests/f/gtao_thickness.gd` (lavapipe): столб 25 см в 0.68 м перед стеной.
  * Стена рядом со столбом: по горизонтам 0.949 от кадра без AO, с толщиной 0.2 м — 0.976 (ореол вдвое слабее).
  * Подножие столба и угол стены остаются затенёнными; открытый пол — 1.0.
* `mariner/tests/f/color_grading.gd`: заплатки известных линейных цветов.
  * Со значениями по умолчанию — без изменений.
  * Баланс белого: 3200 К — серое синеет, яркость 0.18 сохраняется; 10000 К теплее; плюс к оттенку — пурпурнее.
  * Тень/свет красят только свои тона.
  * CDL: offset светлее, power темнее, saturation 0 — серое.
  * 8-битный вывод: оранжевый (3, 0.9, 0.12) без удержания в гамме — (1, 0.9, 0.12), почти жёлтый; с ним —
    (1, 0.30, 0.04), тон (g−b)/(r−b) = 0.272 при входе 0.271.
* `mariner/tests/f/run_shading.sh` (два запуска: настройки выкл., потом по умолчанию):
  * M1: прямой свет на шероховатой плитке под скользящим солнцем ×1.09, на гладкой — ×0.98;
  * M2: прямой свет при AO 0.5 ×0.32;
  * M3: рассеянный свет при AO 0.5 ×1.15.
* Регрессия (lavapipe): E18 `gtao.gd`, E23 `post.gd`, E11, E21, E16, E10, E10b, E15b, E15a, E13, E14a, E14b, E25c —
  зелёные. Серия 0001–0047 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 113/113.
2. `godot --path mariner/tests/f --rendering-driver vulkan -s gtao_thickness.gd` — «gtao_thickness_check ok»;
   `-s color_grading.gd` — «color_grading_check ok»; `run_shading.sh` (или два запуска вручную, см. файл) —
   «shading_check ok».
3. В игре: лес с GTAO — нет тёмных ореолов вокруг стволов. Сравнить можно с `ssao_gtao_thickness = 0`.

## Материалы: блеск ткани, тонкая плёнка, преломление, металлы, рельеф (патч M4 M5 M6 M8 F4 F5 F6, `0048`)

Вторая очередь плана по Filament и докладу CoD WWII (`materials_wwii_plan.md`). Код Filament (Apache 2.0) не брали:
он использован только как список возможностей, всё написано по опубликованным методам.

### M6. Блеск ткани (sheen)

* Включается группой `sheen_*` у BaseMaterial3D:
  * `sheen_enabled`;
  * `sheen_color`;
  * `sheen_roughness`;
  * `sheen_texture` — RGB умножает цвет, альфа умножает шероховатость.
* В своих шейдерах — встроенные `SHEEN` (vec3) и `SHEEN_ROUGHNESS` во `fragment()`.
* Модель:
  * лепесток Charlie (Estevez, Kulla 2017) с видимостью Neubelt;
  * сильнее всего на скользящих углах — бархат, парусина, брезент, флаги;
  * у каждого источника света свой блеск;
  * энергию блеск забирает у основного слоя — по направленному альбедо ткани (на Forward+ — канал cloth таблицы DFG, на Mobile — подгонка, ошибка < 0.16);
  * рассеянный блеск берётся из освещённости.

### F5. Тонкая плёнка (iridescence)

* Включается группой `iridescence_*`:
  * `iridescence_enabled`;
  * `iridescence` — сила;
  * `iridescence_ior` — показатель преломления плёнки, 1.3;
  * `iridescence_thickness_min` / `_max` — толщина, нм, 100 / 400;
  * `iridescence_texture` — R умножает силу, G задаёт толщину между min и max.
* Встроенные: `IRIDESCENCE`, `IRIDESCENCE_IOR`, `IRIDESCENCE_THICKNESS`.
* Модель:
  * отражение «воздух / плёнка / основа» — интерференция по Belcour, Barla 2017 (чувствительность XYZ в пространстве Фурье, два порядка);
  * считается один раз на пиксель для угла взгляда;
  * заменяет Френеля бликов (прямых и рассеянных) в доле `iridescence`.
* Где пригодится: масляная плёнка на воде, побежалость стали, мыльные пузыри.

### F6. Физическое преломление

* `BaseMaterial3D.refraction_physical` (по умолчанию выкл.) с `refraction_enabled`. Параметры:
  * `refraction_ior` — стекло 1.5, вода 1.33;
  * `refraction_thickness`, м — 0 означает тонкое стекло;
  * `refraction_absorption_color` / `_distance` — какой цвет остаётся у света после такого пути внутри.
* Модель:
  * луч взгляда преломляется в пластине;
  * поглощение по Бугеру — Ламберту, как KHR_materials_volume;
  * прошедшая доля уменьшается на Френеля границы и подкрашивается альбедо;
  * размытие — по шероховатости;
  * блик поверхности берётся по показателю преломления (F0 = ((n − 1)/(n + 1))²).
* Альфа альбедо, как и раньше, — сколько света проходит насквозь.
* Где пригодится: стёкла рубки, иллюминаторы, бутылки.

### M4, M8, M5, F4

* **M4** `BaseMaterial3D.detail_normal_rnm` (по умолчанию выкл.) — detail normal накладывается по RNM (Barré-Brisebois, Hill 2012): деталь поворачивается на основную нормаль, а не усредняется с ней, поэтому основной рельеф не мелеет под деталью.
* **M8** `BaseMaterial3D.get_metal_albedo(Metal)` — измеренный F0 13 металлов: алюминий, латунь, хром, медь, золото, железо, ртуть, никель, палладий, платина, серебро, титан, цинк. Значения из «Real-Time Rendering», 4-е изд., табл. 9.2. Возвращается в sRGB — для `albedo_color` при `metallic = 1`. Сталь близка к железу.
* **M5** `Image.normal_map_to_height(depth, invert_green)` и `Image.normal_map_to_cavity(depth, radius, invert_green)` — для материалов без своей AO, как в докладе CoD:
  * высота рельефа из normal map: уравнение Пуассона по наклонам, релаксация от грубого уровня к точному, текстура считается тайлящейся;
  * затенение впадин: горизонт по 8 направлениям, видимая доля неба cos² угла горизонта.
* **F4** — ограничитель шероховатости (сглаживание бликов) под временным апскейлером (FSR 2, FSR 3.1, DLSS, MetalFX) считает разброс нормали в пикселях вывода (× внутр./вывод в квадрате). Раньше считал во внутренних пикселях и при масштабе 58% размывал блики сильнее нужного.

### Исправления к `0047`

* **Mobile**: при включённом `micro_shadowing` (по умолчанию) не компилировались проходы глубины и unshaded — переменная M2 существует только вместе с источниками света. Forward+ это не затрагивало.
* Предупреждение компилятора в E25c (смешение перечисления и числа в условии).

### Прочее

* Compatibility принимает новые встроенные переменные без эффекта (шейдеры с ними компилируются).
* VisualShader-узлов для `SHEEN*` / `IRIDESCENCE*` не было — добавлены в `0049`.
* Своей шероховатости у detail нет — поэтому M4 только для нормалей.

### Проверка

* doctest: `[Mariner][M6]` ×2, `[F6]`, `[M4]`, `[M8]`, `[M5]`. Проверяются встроенные переменные (только fragment), свойства и значения по умолчанию, что сгенерированный шейдер компилируется (в том числе с трипланаром и normal map), значения F0.
* Высота конической ямы 6 текселей: глубина по высоте 5.5, вне ямы ровно; карта в формате DirectX с `invert_green` даёт ту же высоту; затенение в центре 0.82 (расчётное 0.83), на ровном 1.0, глубже — темнее.
* Mariner 119/119.
* `mariner/tests/m/materials.gd` (lavapipe; Forward+ и Mobile):
  * блеск на силуэте 0.018 → 0.595, в центре без изменений;
  * металл без плёнки серый, с плёнкой 400 нм окрашен, оттенок меняется с углом, плёнка 0 нм возвращает серый;
  * преломление: IOR 1.0 показывает стену на месте (разница 0.000), IOR 1.5 сдвигает полосы (0.376), красное поглощение оставляет зелёного 0.036 против 0.605.
* Compatibility — без ошибок компиляции.
* Регрессия (lavapipe): F1, F3, M1–M3, E18, E23, E11, E21, E16, E10, E10b, E15b, E13, E25c — зелёные. Серия 0001–0048 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 119/119.
2. `godot --path mariner/tests/m --rendering-driver vulkan -s materials.gd` — «materials_check ok»; с `--rendering-method mobile` — тоже.

## Ночное зрение, альфа-тест в трассированных тенях (патч F3b E20e, `0049`)

### F3b. Ночное зрение (сдвиг Пуркинье)

* В цветокоррекции F3 (`Environment.color_grading_enabled`) — группа `color_grading_night_vision*`:
  * `color_grading_night_vision` — сила, 0 (выкл.) … 1;
  * `color_grading_night_vision_start` — яркость сцены (до экспозиции), ниже которой начинается ночное зрение, 0.05 (глубокие сумерки);
  * `color_grading_night_vision_end` — где оно полное, 0.0005;
  * `color_grading_night_vision_tint` — оттенок, по умолчанию голубой (0.70, 0.85, 1.35); приводится к яркости 1, важен только тон.
* RS: `environment_set_color_grading_night_vision(env, amount, tint, start, end)`.
* Модель:
  * ночью работают палочки: цвет уходит, синее и зелёное видно лучше красного;
  * скотопическая яркость из XYZ по Larson, Rushmeier, Piatko 1997;
  * переход — по логарифму яркости сцены между start и end (мезопическое зрение), как у Jensen et al. 2000;
  * серый сохраняет яркость, меняется только цвет.
* Считается по яркости **сцены** до экспозиции: автоэкспозиция ночью вытягивает картинку, но цвета всё равно гаснут — как у глаза.
* Где пригодится: ночь в море, луна, сумерки. Включать вместе с ночным освещением; днём ничего не меняет (яркость сцены выше start).

### E20e. Альфа-тест и полупрозрачность в трассированных тенях

* Лучи теней ReSTIR DI (лампы `light_restir`, E20) и трассированные тени солнца/луны (E20b–d, в том числе вода E20c) раньше шли с флагом «всё непрозрачно»: лист-карточка давал тень целым квадратом, `raytracing_opacity` заместителей не работал.
* Теперь у каждого кандидата на пересечение проверяются:
  * `raytracing_opacity` экземпляра — доля лучей, которые он останавливает, на каждую пересечённую поверхность (как в трассировщике путей; ящик с 0.5 пропускает 0.5 × 0.5 = 0.25);
  * альфа-тест материала — alpha scissor по порогу, alpha hash по 0.5; альфа из `albedo_color`, текстуры альбедо и цвета вершин.
* Диэлектрики (вода) для теней остаются непрозрачными, как и раньше.
* Проходу ReSTIR подключены буферы экземпляров и материалов RT-сцены и её текстуры (bindless).
* Цена: лучи теней проверяют треугольники с альфа-тестом по одному — дороже только там, где такие материалы есть в RT-сцене.

### Исправления

* Бэкенд FSR 3: имена ресурсов копировались `wcsncpy` без завершающего нуля при длинном имени — теперь копирование всегда завершает строку.
* VisualShader: выходы `Sheen`, `Sheen Roughness`, `Iridescence`, `Iridescence IOR`, `Iridescence Thickness` у узла вывода spatial (M6, F5); подсказки этих встроенных в текстовом редакторе шейдеров.

### Найдено, не исправлено

* Карты теней солнца с большим угловым размером (`light_angular_distance` 4°) дают вокруг тени тонкого предмета шумный полупрозрачный ореол около 1 м (поиск заслоняющих в мягких тенях Godot): у столба 0.2 м «темноты» в картах 0.35 м. Код карт теней с E20b не менялся, на HEAD 0048 то же самое — по всей видимости, это стоковое поведение. Проверка `sun_shadow.gd` «у основания так же темно, как в картах» переписана: трассированная тень не темнее карт, ядро такое же. **Исправлено в `0053`** (ниже).

### Проверка

* doctest `[Mariner][F3b]` ×2: свойства ночного зрения и метод RS; выходы VisualShader (тип, порядок — после «Bent Normal Map»). Mariner 121/121.
* `mariner/tests/e20/alpha_shadow.gd` (новая, lavapipe): солнце под 0.5 рад, предметы на высоте 3 м:
  * лист с полосами-дырами (alpha scissor): доля освещённого под ним в трассированной тени 0.487, в картах теней 0.487, средняя яркость 0.468 против 0.481;
  * ящик с `raytracing_opacity` 0.5 — 0.231 (две поверхности, ожидаемо 0.25);
  * непрозрачный ящик — 0.000.
* `mariner/tests/f/color_grading.gd`, новый раздел: тёмная заплатка 0.03 с ночным зрением (start 0.5, end 0.01) — (0.026, 0.030, 0.043), яркость сохранена; светлая 0.8 не изменилась; сила 0 ничего не меняет.
* Регрессия (lavapipe): `sun_shadow`, `restir`, `standin_shadow`, F3 `color_grading`, M `materials` — зелёные. Серия 0001–0049 накладывается (с 0050 — 0001–0050).

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 121/121.
2. `godot --path mariner/tests/e20 --rendering-driver vulkan -s alpha_shadow.gd` — «alpha_shadow_check ok» (нужен ray query).
3. `godot --path mariner/tests/f --rendering-driver vulkan -s color_grading.gd` — «color_grading_check ok».
4. На глаз в игре/стенде: ночная сцена с `color_grading_night_vision = 1` — цвета гаснут, светлые огни остаются цветными.

## Исправление 0050 — зависание при старте (компиляция шейдеров)

* Ошибка стока Godot 4.7.2 (Forward+; в Mobile по #123060 — то же с другим мьютексом). Стенд terrain на сервере зависал при старте: 2 из 3 запусков `canopy_shot.gd`, CPU 0.
* Снято gdb со сборкой с отладочными символами:
  * главный поток в `ShaderRD::version_get_shader()` держит мьютекс версии шейдера и ждёт группу компиляции её вариантов (`wait_for_group_task_completion`);
  * оба рабочих потока пула заняты задачами компиляции пайплайнов того же шейдера (`ShaderData::_create_pipeline` → `get_shader_variant` → `version_get_shader`) и ждут тот же мьютекс;
  * задачи компиляции вариантов стоят в очереди за ними — потоков для них нет.
* Чем меньше потоков в пуле, тем чаще (на сервере их 2). На ПК с 8+ потоками — редко, но возможно, если задач пайплайнов одного шейдера больше, чем потоков.
* Исправление: варианты шейдеров компилируются в своём пуле потоков (`ShaderCompilationPool`, механизм пулов по имени уже есть в 4.7.2; так же сделано в upstream PR #103506, потом в upstream убрано в пользу сужения других блокировок — эту не покрывает). Свой пул создаётся при первой компиляции; если шейдеры берутся из кэша — не создаётся.
* Проверка: стенд 6 из 6 запусков без зависания («spots» через 15–21 с; до исправления — стоял > 240 с); doctest 121/121; `alpha_shadow`, `restir`, F `color_grading`, M `materials` (Mobile) — зелёные; серия 0001–0050.

## Микшер, контраст, вибранс, кривые (патч F3c, `0052`)

* Дополняет цветокоррекцию F3 (`Environment.color_grading_enabled`, Forward+) до набора Filament; по умолчанию ничего
  не меняет. Порядок: баланс белого → **микшер** → ночное зрение (F3b) → тени / середина / света → ASC CDL и
  **контраст** (ACEScct) → **вибранс** → насыщенность → **кривые** → тонмаппер → удержание в гамме.
* `color_grading_mixer_red / _green / _blue` — строки микшера 3×3: веса входных R, G, B в выходном канале.
* `color_grading_contrast` — контраст вокруг среднего серого (0.18) в ACEScct: одинаково в каждом стопе, тон не
  меняется.
* `color_grading_vibrance` — насыщенность, которая сильнее меняет слабо насыщенные цвета (кожа, небо, листва):
  хроматичность × `1 + (v − 1)(1 − насыщенность)`.
* Кривые по каналам в линейном свете (`color_grading_curves_shadow_gamma`, `_mid_point` 0.18, `_highlight_scale`):
  ниже опорной точки `m (x/m)^gamma` (тени), выше `m + (x − m) · scale` (света), непрерывно в ней.
* RS: `environment_set_color_grading_channel_mixer(env, red, green, blue)`,
  `environment_set_color_grading_curves(env, contrast, vibrance, shadow_gamma, mid_point, highlight_scale)`.
* Проверка: doctest `[Mariner][F3c]` (значения по умолчанию, ограничения, RS). `mariner/tests/f/color_grading.gd`,
  новый раздел (lavapipe):
  * по умолчанию — без изменений;
  * микшер R↔B: оранжевый (3.0, 0.9, 0.12) → (0.12, 0.9, 3.0);
  * контраст 1.5: средний серый 0.180 на месте, тёмный 0.03 → 0.012, светлый 0.8 → 1.69;
  * вибранс 2: хроматичность тонированного серого ×1.49, оранжевого ×1.10 — ровно по формуле (насыщенность 2: ×2.00
    и ×1.70);
  * кривые: тень 1.5 — тёмный 0.03 → 0.012, остальное на месте; свет 0.5 — светлый 0.8 → 0.49; гамма только у
    красного — тёмный серый уходит в циан.
  Регрессия: Mariner 124/124, `f/dof`, `e23/post` (Forward+, Mobile, Compatibility), `m/materials` — ok; серия
  0001–0052.

## DOF сбором (патч F2, `0051`)

* Настройка проекта `rendering/camera/depth_of_field/depth_of_field_mode`: **Gather** (по умолчанию) / Bokeh (Classic).
  Сбор — Forward+ и один вид; Mobile, Compatibility и стерео — всегда классический bokeh.
* Параметры те же, что у классики: CoC — из `CameraAttributes` (расстояния, переходы, `dof_blur_amount`, физическая
  камера), форма диафрагмы — `depth_of_field_bokeh_shape` (квадрат, шестиугольник, круг), качество —
  `depth_of_field_bokeh_quality` (колец выборок 2 / 3 / 4 / 5 — 25 / 49 / 81 / 121 выборка), `depth_of_field_use_jitter` —
  кольца поворачиваются каждый кадр (под TAA / DLSS / FSR).
* Свой код по публикациям (Jimenez 2014, CoD: AW; Abadie 2018, UE4; Sousa 2013, CryEngine 3), не код Filament.
  `effects/gather_dof.{h,cpp}`, `shaders/effects/gather_dof.glsl`, шесть проходов:
  1. Половинное разрешение: цвет и знаковый CoC (ближний < 0). Блок 2×2 на краю резкого берёт цвет только размытых
     пикселей (с весом по CoC) — иначе цвет резкого предмета разносится сбором ореолом. Ближний план «побеждает» — край
     переднего плана только расширяется.
  2. Тайлы 8×8: наибольший ближний и дальний CoC.
  3. Ближний CoC растекается на тайлы, до которых дотягивается.
  4. Сбор кольцами в форме диафрагмы, радиус — CoC тайла. Фон (дальний и в фокусе): выборка засчитывается по
     `min(её CoC, свой CoC)` — размытый фон не наползает на резкие предметы ближе него. Передний план: свой слой с
     покрытием (½ на силуэте). Под передним планом — собранный фон: край размытого переднего плана полупрозрачный.
  5. Медиана 3×3 обоих слоёв (узор колец, одиночные выборки).
  6. Сведение в полном разрешении: резкий кадр, фон по своему дальнему CoC, передний план поверх.
* Блик становится диском формы диафрагмы радиусом ≈ CoC, энергия сохраняется.
* Проверка: doctest `[Mariner][F2]` ×2 (настройка, по умолчанию Gather; кольца по качеству, стороны по форме, push
  constant 80 байт). `mariner/tests/f/dof.gd` (lavapipe):
  * стена в полосах размыта (σ 0.285 → 0.017; классика 0.024), среднее сохранено (0.317 = расчётное линейное);
  * возле резкой планки с ней и без неё — 1.001 (классика 1.015), сама планка резкая;
  * край ближнего ящика размыт в обе стороны: снаружи темнее (0.603 → 0.257), внутри просвечивает стена (0 → 0.105);
  * блик — шестиугольник радиусом 13.2 px при CoC 12.8, энергия ×1.08.
  Регрессия: Mariner 123/123, `f/color_grading`, `f/gtao_thickness` — ok; серия 0001–0051.
* На ПК: `run_e2e.ps1 -Only f`; на глаз — фоторежим / камера с DOF: нет светлой или тёмной каймы вокруг резкого в
  фокусе, передний план мягко заходит на фон.

## Исправление 0053 — мягкие тени солнца (PCSS) и поле EditorDock

Ошибки стока Godot 4.7.2, найдены сравнением с трассированной тенью E20b (`mariner/tests/e20/sun_shadow.gd`: солнце 4°, столб 0.2 × 4 м, свет под 45°).

* **Ореол вокруг тонких предметов.** Поиск заслоняющих считал заслоном любой тексель диска поиска ближе к свету, а долю полутени делил по формуле перспективного света `(1 - blocker)`. Для точки у основания столба заслоном шёл весь столб, полутень раздувалась до всего радиуса поиска: шумный полупрозрачный ореол, у основания 0.35 м «темноты» вместо 0.2. Теперь:
  * тексель — заслон этой точки, только если его конус полутени до неё дотягивается;
  * доля считается для ортографического света: `(blocker - z) / (1 - z)`;
  * добавлена выборка в самой точке (ядро тени).
* **Нет смягчения с расстоянием.** Радиус поиска достаёт до ближней плоскости каскада (десятки метров), а полутени — сантиметры. Выборки поиска теперь идут по радиусам логарифмически, от текселя до всего радиуса. Заодно выяснилось: радиус в этом месте отрицательный (направление света в шейдере — к свету), и все выборки стока ложились на край диска. Поэтому у кончика тени карты давали ту же резкость, что и у основания.
* **Полутень вдвое шире.** Радиус полутени на метр брался как тангенс всего углового диаметра светила. Теперь — тангенс половины (`LightStorage::directional_penumbra_tan()`), как у трассированных теней и в физике.
* **Самозатенение наклонных поверхностей в ядре фильтра.** Ядро сравнивало все выборки с одной глубиной, и пол, наклонённый к свету, затенял сам себя в половине ядра: у кончика тени «темноты» было на 35 % больше. Теперь каждую выборку сдвигает градиент глубины плоскости приёма, вычисленный из нормали и матрицы каскада; наклон ограничен значением 8.
* **`EditorDock::current_layout`** читался неинициализированным при первом `EditorDockManager::_move_dock()` каждой панели (valgrind, 25 сообщений при старте редактора). Теперь он `DOCK_LAYOUT_NONE` до первого прикрепления, как в upstream Godot (константа не экспортирована).

### Проверка

* `sun_shadow.gd`, «темнота» в метрах, σ в метрах:

  | Где | Стоковые карты | Карты 0053, 8 выборок | Карты 0053, 32 выборки | Трассировка | Физика |
  |---|---|---|---|---|---|
  | У основания | 0.35 / — | 0.198 / 0.059 | 0.199 / 0.059 | 0.201 / 0.061 | 0.2 / 0.060 |
  | У кончика | 0.159 / 0.061 | 0.175 / 0.084 | 0.192 / 0.098 | 0.198 / 0.119 | 0.2 / 0.106–0.118 |

  Новые проверки сцены:
  * у основания карты так же темны и широки, как трассированная тень;
  * у кончика карты мягче, чем у основания (σ больше в 1.3 раза и более);
  * полная «темнота» вдоль тени одна и та же.

  Выборок по умолчанию («Soft Low», 8) мало, поэтому полутень у кончика зернистая. Это ограничение качества, оно решается настройкой `directional_shadow/soft_shadow_filter_quality`.
* doctest `[Mariner][fixes]`: радиус полутени (солнце 0.53° — 4.6 мм на метр) и пустая раскладка у нового `EditorDock`. Mariner 126/126.
* valgrind, `--import` редактора: 0 ошибок (было 25).
* Регрессия на lavapipe, все проверки зелёные:
  * e20: `sun_shadow`, `alpha_shadow`, `restir`, `standin_shadow`, `standin_scale`, `sea`, `ddgi`, `ddgi_toggle`, `gpu_static`, `gpu_lod`, `flora_proxy`;
  * F: `shading`, `color_grading`, `dof`, `gtao_thickness`;
  * M: `materials`; E23: `post`; E25b: `gpu_occlusion`.
* Серия 0001–0053 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 126/126.
2. `tests\run_e2e.ps1 -Only e20`: `sun_shadow.gd` с новыми проверками карт.
3. На глаз в стенде terrain и в игре: тени столбов, мачт и стволов у основания без серого ореола, к концу мягче.

## Хвосты E13 и E14 (патчи E13b `0070`, E14c `0071`)

Решение 12.11: делаем сейчас, не дожидаясь запроса Terra.

### E13b — Hi-Z пирамида кадра для эффектов

* Раньше Terra и эффекты строили свои пирамиды из глубины сами.
* **`RenderSceneBuffersRD.get_hiz(update = false)`** — текстура RG32F внутреннего размера со всеми мипами (по слою
  на вид):
  * `r` — самая дальняя «сырая» глубина, которую покрывает тексель (обратный Z: 0 — небо), `g` — самая ближняя;
  * уровни нечётного размера отдают последнюю строку и столбец последнему текселю следующего, поэтому каждый уровень
    покрывает всю глубину;
  * строится compute-шейдером (`RendererRD::HiZPyramid`: копия, затем свёртка по уровню) при первом вызове в кадре;
    `update = true` перестраивает после того, как глубины дорисовали.
* **`get_hiz_mipmap_count()`** — число мипов.
* Forward+ и Mobile. В Mobile нет обратного вызова после непрозрачных — брать из эффекта `PRE_TRANSPARENT`.
  В Compatibility нет compute — пирамиды нет.

### E14c — второй vec4 своих данных на экземпляр MultiMesh

* Раньше у экземпляра было 4 float своих данных.
* **`MultiMesh.use_custom_data2`** (вместе с `use_custom_data` и 3D-трансформами), **`set` / `get_instance_custom_data2`**,
  в вершинном шейдере — **`INSTANCE_CUSTOM2`**. В `buffer` экземпляр занимает на 4 float больше, после своих данных.
* RenderingServer: `multimesh_allocate_data(..., use_indirect, custom_data2_format)` (старая форма из 6 аргументов
  оставлена для совместимости), `multimesh_instance_set` / `get_custom_data2`, `multimesh_uses_custom_data2`.
* Forward+ и Mobile — бит специализации (шаг буфера и чтение второго vec4); интерполяция физики смешивает оба vec4.
* Compatibility хранит раскладку буфера, но свободного атрибута вершины там нет: `INSTANCE_CUSTOM2` читает
  `vec4(0.0)`.
* **Исправление E10:** кэш теней спрашивал у каждого MultiMesh буфер косвенных команд, и Compatibility печатал ошибку
  на каждый («GLES3 does not implement indirect multimeshes»).

### Проверка

* doctest `[Mariner][E13b]`, `[E14c]`: методы и аргументы; `use_custom_data2` нельзя переключить при экземплярах;
  буфер 20 float на экземпляр, другой размер отвергается; `INSTANCE_CUSTOM2` — только в вершинном шейдере. Mariner
  160/160.
* `mariner/tests/g/hiz.gd` (Forward+, Mobile): ящик слева, небо справа. Первый уровень — глубина; каждый тексель
  каждого уровня — точный диапазон нижних; последний 1×1 — 0 (небо) и ближняя глубина ящика.
* `mariner/tests/g/custom_data2.gd` (все три рендера): три экземпляра — красный из `INSTANCE_CUSTOM`, зелёный и синий
  из `INSTANCE_CUSTOM2`, по экземплярам и через буфер. В Compatibility первое — верно, второе — 0, ошибок нет.
* Регрессия на lavapipe, 41 сцена зелёная. Серия 0001–0071 накладывается.

### Проверка на ПК

1. Сборка (меняются заголовки RS — полная), `build_windows.bat tests` — Mariner 160/160.
2. `tests\run_e2e.ps1 -Only g` — 13 сцен ok, новые `hiz` и `custom_data2`.
3. Terra: пирамида кадра — `render_data.get_render_scene_buffers().get_hiz()` в своём эффекте вместо своей сборки
   Hi-Z; лишние данные экземпляра — `use_custom_data2` и `INSTANCE_CUSTOM2`.


## Октаэдрические импостеры с глубиной (патч G5e `0072`)

Для дальних моделей, чью форму коробка не держит: краны, мачты, суда, решётчатые башни. Деревья — не сюда (у них
свой путь).

* **`OctahedralImpostorBaker`** (`frames` 12, `frame_size` 128 px, `hemisphere`, `padding`) — `bake(узел)`
  фотографирует видимую геометрию ортокамерой с `frames × frames` направлений октаэдрической карты (вся сфера или
  верхняя полусфера). Каждый кадр хранит альбедо, нормаль в пространстве объекта, глубину передней поверхности и
  глубину ближайших задних граней — где луч выходит из первой встреченной детали.
* Результат — `ArrayMesh` из одного квада с `ShaderMaterial` (`get_shader()`), текстуры внутри материала —
  меш можно сохранить ресурсом.
  * Вершинный шейдер разворачивает квад к камере (в проходах теней — к свету) и выбирает 3 кадра вокруг
    направления взгляда с барицентрическими весами.
  * Фрагментный трассирует луч взгляда через глубину каждого кадра (тело — между передней и задней глубиной;
    64 шага и уточнение делением пополам), смешивает альбедо и нормали, пишет `DEPTH` точки попадания —
    пересечения с водой и рельефом, тени.
  * Почему задняя глубина — ближайшие задние грани, а не дальняя поверхность: иначе пространство между стрелой
    крана и причалом под ней становится «телом», и стрела двоится.
* Редактор: **Project → Tools → Bake Octahedral Impostor** — как Bake Box Impostor (меш рядом со сценой,
  `*_octahedral_impostor.res`, узел-сосед с тем же трансформом).
* **Исправление G5b/G5c:** в Compatibility глубина из клипа −1..1 не переводилась в 0..1 — коробочные импостеры
  писали неверную глубину. Теперь переводится (и в новом шейдере).
* Ограничения: тонкие детали в 1–2 текселя кадра между кадрами местами рвутся (порог альфы 0.35 — меньше потерь);
  однослойные поверхности толщиной 2 текселя; материалы не BaseMaterial3D снимаются отладочным unshaded (Forward+).

### Проверка

* doctest `[Mariner][G5e]`: октаэдрическая карта туда и обратно для всей сферы и полусферы (все точки сетки),
  базис кадра ортонормирован и правый, шейдер компилируется. Mariner 162/162.
* `mariner/tests/g/octahedral_impostor.gd` (все три рендера): портальный кран (основание, мачта, стрела 15 м, трос,
  крюк, противовес, раскос), запечён 12×12 кадров по 256 px, сравнение с моделью с 60 м (800×600) — с запечённого
  направления, между кадрами, сбоку, сверху, снизу: IoU силуэта 0.90–0.94, за пиксель от силуэта модели ≤ 1.2 %,
  средняя разница цвета ≤ 0.035 (Forward+); причал 3 м срезает основание так же, как у модели (глубина); тень на
  земле — 0.0052 против 0.0059.
* Регрессия на lavapipe, 45 сцен зелёные (добавлены импостеры в Compatibility). Серия 0001–0072 накладывается.

### Проверка на ПК

1. Сборка (полная — 0062–0072), `build_windows.bat tests` — Mariner 162/162.
2. `tests\run_e2e.ps1 -Only g` — 14 сцен ok, новая `octahedral_impostor`.
3. В редакторе: выделить узел с моделью крана → Project → Tools → Bake Octahedral Impostor, посмотреть издали.


## Прокрутка каскадов кэша теней (патч E10c `0073`)

Решение 12.11 (пользователь): делаем, хоть это и время кадра.

* Раньше (E10) каскад, сдвинувшийся вместе с камерой, перерисовывал все статические тени заново — то есть почти
  каждый кадр при движении.
* Теперь, если каскад сдвинулся на целое число текселей поперёк света (вдоль света — как угодно):
  * кэш там, где старый и новый каскады перекрываются, копируется со сдвигом, глубина сдвигается на изменение
    ближней плоскости;
  * открывшиеся полосы очищаются, в них рисуются только статические тени, задевающие полосу (своя часть проекции);
  * тени, которые раньше были за дальней плоскостью и теперь достают до перекрытия, дорисовываются поверх.
* Когда нельзя (каскад перерисовывается целиком, как раньше): там, где каскады перекрываются, статический объект
  изменился, исчез, спрятан, стал динамическим или только что стал статическим. Отбор сравнивает статические тени
  каскада с прошлым кадром по RID, версии и рамке против старой и новой пирамид отсечения.
* Статические тени при включённом кэше не проходят «light culler» (он зависит от камеры) — иначе набор менялся бы
  при каждом повороте.
* Настройка `rendering/lights_and_shadows/directional_shadow/cache_scrolling` (вкл. по умолчанию); в
  `directional_shadow_cache_get_stats()` — `scrolls`, `scroll_strip_instances`, `total_scrolls`. Только Forward+.

### Проверка

* `mariner/tests/e10/shadow_scroll.gd` (lavapipe): 400 колонн, камера проходит три маршрута по 12 шагов (поперёк
  солнца, вдоль, вперёд-назад и вверх) дважды — с прокруткой и без. Картинки на каждом шаге совпадают (среднее
  отличие ≤ 0,000005, не больше 7 пикселей из 130 тыс. на краях теней — округление глубины); 0 полных перерисовок
  против 42–47. Статический объект, передвинутый или спрятанный посреди маршрута, — полная перерисовка, картинка та
  же. Кадр при ходьбе на lavapipe: 228 мс с прокруткой против 340 мс.
* `mariner/tests/e10/shadow_cache.gd` обновлён (движения камеры теперь прокручивают, а не перерисовывают).
* doctest `[Mariner][E10c]`, Mariner 163/163. Регрессия — 48 сцен зелёные.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 163/163.
2. `tests\run_e2e.ps1 -Only e10` — `shadow_scroll` и `shadow_cache` ok.
3. В игре с кэшем теней (`directional_shadow/cache`): при ходьбе/качке тени не «прыгают», в статистике кэша растёт
   `total_scrolls`, а не `total_refreshes`.

## Трассировка лучей на D3D12 (патч E5d `0075`)

Решение 12.11 (пользователь): «делай уже RT на DX12».

* Раньше всё RT форка (TLAS сцены E5a, трассировка пути E5c, DDGI E12, ReSTIR и тени лучами E20) работало только на
  Vulkan; на D3D12 — «нет поддержки».
* Теперь — и на D3D12 (DXR 1.1: ray query в compute, конвейер трассировки, BLAS/TLAS):
  * **Основа — PR апстрима godotengine/godot#118654** (Skyth, MIT): DXR в драйвере D3D12, шейдерные конфиги RT в
    контейнере, Mesa с ray query (`godot-nir-static`, ветка `raytracing-rel`). Скрипт
    `misc/scripts/install_d3d12_sdk_windows.py` теперь ставит эту Mesa.
  * **Буферы мешей — массив storage-буферов, а не адреса** (buffer device address): в DXIL нет указателей. В записи
    экземпляра — номер буфера и смещение в словах; массив — binding 30 набора сцены, 4096 элементов (0 — пустышка),
    `RenderSceneBuffersRD.get_raytracing_geometry_buffers()`. То же на Vulkan — один код шейдеров.
  * **Массивы storage-буферов в RD** (`ShaderUniform.array_count`, рефлексия, Vulkan и D3D12) — раньше RD их не умел.
    Версии контейнера шейдеров подняты — кэш шейдеров пересоберётся.
  * **Bindless-текстуры на D3D12**: массив `texture2D textures[]` получает 16384 дескриптора (как на Vulkan),
    неиспользуемые — пустые. Mesa не объявляла ресурс для массива без размера (хэндл указывал на несуществующий) —
    контейнер задаёт ему размер до перевода в DXIL.
  * **Неоднородные индексы на D3D12**: Mesa не помечает хэндлы `NonUniformResourceIndex`, а без пометки неоднородный
    индекс в DXIL — неопределённое поведение (на AMD — неверные данные). Шейдеры сцены на D3D12 читают массивы
    «водопадом» — по одному индексу волны за раз (`RT_NONUNIFORM_WATERFALL`). На Vulkan — как было, `nonuniformEXT`.
  * С `rendering/raytracing/scene_acceleration_structures` куча дескрипторов D3D12 — не меньше 1 000 000
    (у RT-наборов тысячи дескрипторов).
  * Ray query требует shader model 6.5 — контейнер его поднимает.
* Исправления, найденные по пути:
  * `MultimeshShadowCull` (E14b) на D3D12 не собирался: динамический индекс в push-константы (на D3D12 это root
    constants) — плоскости теперь проверяются по одной.
  * Ошибка создания конвейера теперь называет шейдер.
  * Стоковый `install_iat_hook` (Windows) звал `VirtualProtect(..., nullptr)` — падение под Wine; исправлено.
  * Макросы `near` / `far` из `windef.h` ломали сборку `PlanarReflection3D` и тестов под Windows.

### Проверка

* На сервере D3D12 проверяется под Wine: Windows-сборка форка (MinGW) + vkd3d-proton (D3D12 → Vulkan) + DXVK `dxgi` на
  lavapipe. `SUPPORTS_RAY_QUERY` и `SUPPORTS_RAYTRACING_PIPELINE` — `true`.
* Все 10 RT-сцен на D3D12 — ok (`mariner/tests/e12`, `e20`; в `e12` добавлены `pt_smoke`, `ddgi_toggle`,
  `standin_shadow`): `pt_smoke` (те же числа, что на Vulkan: растр 0.4400, путь
  0.2484), `ddgi`, `ddgi_toggle`, `channels`, `sea`, `flora_proxy`, `restir`, `sun_shadow`, `alpha_shadow`,
  `standin_shadow`.
* Под vkd3d-proton 3.0b `ParticlesShaderRD`, `SdfgiDirectLight` и `DdgiTrace` не собирались — это ошибка
  структуризатора dxil-spirv (переводчик внутри vkd3d): свежий dxil-spirv переводит тот же DXIL без ошибок (сцены
  выше — с ним). На настоящем D3D12 этого слоя нет.
* doctest `[Mariner][E5d]` (рефлексия массивов буферов и текстур без размера, сериализация, «водопад» компилируется),
  Mariner 166/166 (и Windows-сборка под Wine — 166/166). Регрессия на Vulkan — 53 сцены зелёные.

### Проверка на ПК

1. Поставить новую Mesa: `python misc/scripts/install_d3d12_sdk_windows.py` (качает `godot-nir-static`
   `raytracing-rel`), затем полная сборка (0062–0075), `build_windows.bat tests` — Mariner 166/166.
2. Игра на D3D12 (`--rendering-driver d3d12`) с `rendering/raytracing/scene_acceleration_structures`: F11 —
   фоторежим (трассировка пути), DDGI и тени лучами как на Vulkan. В логе нет «Failed to create … pipeline».
3. `tests\run_e2e.ps1 -Only e12,e20 -Driver d3d12` (новый параметр `-Driver`, по умолчанию `vulkan`) — все ok; то же
   без `-Driver` — на Vulkan.
4. Особенно — на AMD: картинка пути / DDGI на D3D12 совпадает с Vulkan (без «водопада» там были бы мусорные
   текстуры и геометрия).

## Mesh-шейдеры на D3D12 (патч E7b `0076`)

Решение 12.11 (пользователь): «Mesh/task-шейдеры на D3D12 сейчас важнее, DXC так DXC».

* Раньше (E7) mesh/task-шейдеры были только на Vulkan: на D3D12 шейдеры переводятся из SPIR-V в DXIL библиотекой Mesa,
  а она не знает стадий mesh/amplification.
* Теперь стадии **mesh-конвейера** (task, mesh, fragment) идут другим путём, остальные шейдеры — как раньше, через Mesa:
  * **SPIR-V → HLSL** — SPIRV-Cross (Apache 2.0; он уже был в движке для Metal, теперь в сборку взят и его HLSL-бэкенд).
    Ресурсам даются те же регистры, что строит драйвер D3D12 (набор × 100000000 + привязка × 100000, push-константы —
    корневые константы), позиции вершин mesh-стадии переворачиваются по Y (как вершинный шейдер через Mesa).
  * **HLSL → DXIL** — DirectX Shader Compiler (лицензия LLVM/NCSA): `dxcompiler.dll` грузится при компиляции шейдера.
    Если рядом лежит `dxil.dll`, DXC ещё и проверяет результат; подпись DXIL контейнер ставит сам в любом случае.
  * Контейнер сам отмечает, какая стадия какой ресурс использует (для корневой сигнатуры), видимость корневых параметров
    для amplification и mesh.
  * Драйвер: `SUPPORTS_MESH_SHADER` / `SUPPORTS_MESH_SHADER_INDIRECT_COUNT` — при mesh shader tier 1, шейдерной модели
    6.5 и найденном `dxcompiler.dll`; лимиты D3D12 (256 вершин / примитивов, 128 потоков в группе, payload 16 КБ,
    группы по 65535); PSO с AS/MS/PS; `DispatchMesh`, `ExecuteIndirect` с аргументами `DISPATCH_MESH` (и со счётчиком).
* Ограничение: константы специализации в mesh-конвейерах на D3D12 остаются со значениями по умолчанию (SPIRV-Cross
  вписывает их в HLSL; движок пишет предупреждение).
* Сборка: `misc/scripts/install_d3d12_sdk_windows.py` теперь скачивает и DXC (v1.8.2505.1) в `build_deps\dxc`, SCons
  (опция `dxc_path`) кладёт `dxcompiler.dll` и `dxil.dll` в `bin` форка рядом с exe. **Для игры** эти две DLL тоже
  должны лежать рядом с exe (иначе на D3D12 mesh-шейдеров нет — как раньше, без ошибок).

### Проверка

* doctest `[Mariner][E7b]` (Windows-сборка, под Wine на сервере): HLSL получает регистры драйвера и переворот Y,
  ошибки SPIRV-Cross не роняют движок; контейнер task + mesh + fragment собирается DXC (с проверкой `dxil.dll` и без
  неё), DXIL подписан, ресурсы размечены по стадиям, сериализация. Windows — 168/168, Linux — 166/166.
* `mariner/tests/e7/mesh_shader.gd` (новая): четыре квада из буфера, только mesh; task + mesh с per-primitive выходом;
  indirect; indirect со счётчиком. На Vulkan (lavapipe) — ok. На D3D12 на сервере шейдеры и PSO создаются, но
  vkd3d-proton на lavapipe mesh-шейдеры не рисует вовсе (его собственные тесты тоже падают) — **рисование на D3D12
  проверяется только на ПК**.
* RT на D3D12 после изменений — `pt_smoke`, `ddgi` ok.

### Проверка на ПК

1. `python misc/scripts/install_d3d12_sdk_windows.py` (теперь 4 шага, последний — DXC), полная сборка (0062–0076),
   в `bin` форка должны появиться `dxcompiler.dll` и `dxil.dll`. `build_windows.bat tests` — Mariner 168/168.
2. `tests\run_e2e.ps1 -Only e7 -Driver d3d12` — `mesh_shader` ok; то же без `-Driver` (Vulkan).
3. Игра на D3D12: отладочный вид Shift+F4 рисует mesh-шейдерами, как на Vulkan.

## Генерация кадров FSR 3 на D3D12 (патч E24c `0080`)

Решение 13.11 (пользователь): «делаем dx12 fsr».

* Раньше генерация кадров FSR 3 (E24b) работала только на Vulkan: второй показ (`swap_chain_acquire_extra_framebuffer`)
  был только в драйвере Vulkan.
* Теперь и в драйвере **D3D12**. DXGI всегда показывает текущий back buffer, поэтому:
  * при запросе дополнительного изображения драйвер меняет местами содержимое framebuffer'ов текущего back buffer'а и
    промежуточной текстуры: сгенерированный кадр рисуется в текущий back buffer, обычный — в промежуточную текстуру;
  * при показе — `Present` сгенерированного, обмен отменяется, копия промежуточной текстуры в новый текущий back
    buffer, `Present` отрисованного (с `0081`);
  * нужно не меньше трёх back buffer'ов (RenderingDevice добавляет один, пока генерация включена); при изменении размера
    окна этот кадр идёт без генерации.
* **Исправление `0081`.** Первая версия рисовала обычный кадр в *следующий* back buffer — на ПК (RTX 2070) через
  несколько секунд устройство терялось (`0x887A0005`; дампа Aftermath нет, отладочный слой молчит, а с ним тест
  проходит — гонка). DXGI синхронизирует запись GPU только с *текущим* back buffer'ом. Теперь обычный кадр рисуется
  в промежуточную текстуру swap chain (того же формата), сгенерированный — в текущий back buffer; после первого
  `Present` маленький список команд (свои аллокаторы и fence) копирует промежуточную текстуру в новый текущий back
  buffer, и он показывается вторым `Present`. Цена — одно копирование кадра на экран.
* **Найденная ошибка: FSR 3 на D3D12 не работал вообще**, и апскейлер тоже: при компиляции его шейдеров движок падал
  (`Index p_index = 1 is out of bounds (size() = 1)`). Драйвер D3D12 кодирует ресурс в номер регистра как
  набор × 10⁸ + привязка × 10⁵ (те же числа вшиты в Mesa), а сэмплеры FidelityFX стояли на привязках 1000 и 1001: это
  10⁸, то есть «набор 1». Сэмплеры перенесены на 900 и 901 (патч `thirdparty/amd-fsr3/patches/0003`), а контейнер D3D12
  при привязке ≥ 1000 теперь пишет понятную ошибку вместо падения.
* Документация: `Viewport.frame_generation` — «Vulkan or Direct3D 12».

### Проверка

* doctest `[Mariner][E24c]` (Windows-сборка): контейнер D3D12 собирает вычислительный шейдер с сэмплером на привязке
  999, а с привязкой 1000 возвращает ошибку без падения. Windows — 169/169, Linux — 166/166.
* `mariner/tests/e24/fg.gd` на D3D12 (Wine + vkd3d-proton на lavapipe) — `fg_check ok`: показано не меньше 24
  сгенерированных кадров из 30, сгенерированный кадр ровно посередине, интерфейс в нём, неподвижный куб не плывёт,
  выключенная генерация — 0. `fsr3.gd` на D3D12 — ok. На Vulkan оба теста — ok, как раньше.

### Проверка на ПК

1. Сборка `build_windows.bat tests` — Mariner 169/169.
2. `tests\run_e2e.ps1 -Only e24 -Driver d3d12` — `fsr3` и `fg` ok; то же без `-Driver` (Vulkan).
3. Игра на D3D12 с `SCALING_3D_MODE_FSR3` и `frame_generation = true` при V-Sync: на экране вдвое больше кадров, чем
   отрисовано (счётчик `RenderingServer.get_frame_generation_presented_count()`).

## Снимки фич и прогон всех e2e-сцен (18.11, `0106`)

* `run_e2e.ps1 -Shots`: у каждой сцены переменная `MARINER_SHOTS` = `tests/_runs/<прогон>/shots/<сцена>/`; сцена
  сохраняет туда каждый кадр, который читает для проверки (`<сцена>_<NN>.png`, не больше 60; функция `_mshot()` в
  каждой сцене; без переменной — ничего не пишется). Сцены без чтения кадра (`particles_depth`, `overhead_particles`,
  `g/hiz`, `gbuffer`) сохраняют последний кадр перед итогом.
* `tests/shots/compose.py <прогон>/shots docs/shots` (Python + Pillow) собирает из выбранных кадров
  (`tests/shots/shots_map.json`: патч → [сцена, номер кадра]) картинки таблицы — `docs/shots/<патч>.png`.
* Прогон всех сцен на сервере (lavapipe, Vulkan): все проверки ok, **но у `e22/particles_depth` и
  `g/overhead_particles` — по ~1000 ошибок** `Parameter "multimesh" is null`: частицы тоже помечены как MultiMesh, и с
  `0093` (V5-T1) заполнение списка камеры спрашивало у хранилища сеток, не программный ли растеризатор у их RID
  частиц. **`0106`**: частицы пропускаются; ошибок 0 (кроме звука), проверки ok. На ПК с 10–11.11 эти сцены целиком не
  запускались — ошибка не была видна.

### Проверка на ПК

1. `build_windows.bat` (изменён `render_forward_clustered.cpp`).
2. `tests\run_e2e.ps1 -Shots` — все папки, Vulkan; в итоге — «N of N ok», колонка Errors — 0, строка `Shots: …`.

Прогон ПК 18.11 (`tests/_runs/20261118_044649`, журнал `docs/pc_checks.md`): 69 из 71 ok, ошибок 0, 593 снимка;
картинки таблицы (`docs/shots/`) — из него. Два провала — `0107`.

## Буфер прямоугольников программного растеризатора по вьюпортам (`0107`, 18.11)

* **Ошибка:** `v5/sw_resolve.gd` на ПК (Vulkan, RTX 2070) изредка: программный вид UV пуст — только фон (прогон
  `20261118_044649`: 1.0000 пикселей отличаются; `20261117_221656`: 0.5729). Остальные четыре вида и сервер — ok.
* **Причина:** прямоугольник каждого объекта на экране (по нему рисуется resolve — два треугольника, `sw_raster.glsl`
  пишет его атомарно) лежал в одном буфере на все вьюпорты кадра. Каждый вьюпорт очищает его перед растеризацией;
  в сцене 10 вьюпортов, 6 из них программные, и очистка следующего вьюпорта на GPU настигала рисования
  предыдущего — прямоугольник нулевой, resolve не рисуется («нет пикселей»). На lavapipe команды идут строго по
  порядку — не воспроизводится.
* **Исправление:** буфер (512 байт) — в данных вьюпорта (`RenderBufferDataForwardClustered::sw_raster_bounds`,
  создаётся при первой растеризации, освобождается с буферами вьюпорта), как и сам буфер видимости.
* **`e19/drs.gd`** (`3.10 <= 2.00`): не ошибка движка — GPU ноутбука сбросил частоты между замером полного
  разрешения (4.54 мс) и замером на 0.4 (3.10 мс — 68 % вместо ожидаемых ~33 %, как 10.11: 5.15 → 1.71 мс). Тест
  теперь при промахе один раз заново меряет полное разрешение и цель.
* `scene/resources/surface_tool.cpp`: `#include <cfloat>` — `FLT_MAX` (V1) находился только через сборку SCU; сборка
  MinGW без `scu_build` падала.
* Сервер: `v5` 4 из 4 (Vulkan; D3D12 под Wine — тоже), `e19/drs`, регрессия (65 сцен) — ok.

### Проверка на ПК

1. `build_windows.bat` (изменены `render_forward_clustered.cpp/.h`, `render_sw_raster.cpp/.h`, `scene/resources/surface_tool.cpp`).
2. `tests\run_e2e.ps1 -Only v5` три раза (Vulkan) и один раз `-Driver d3d12` — `sw_resolve` везде ok.
3. `tests\run_e2e.ps1 -Only e19` — `drs` ok.

**ПК 18.11 — ok** (журнал `docs/pc_checks.md`): `v5` 4 из 4 трижды на Vulkan и раз на D3D12, ошибок 0; `sw_resolve`
UV 0.0020, `sw_split` 3–4 пикселя из 40960; `e19/drs` — 5.45 → 0.87 мс (16 %), повтор замера не понадобился.

## Программный растеризатор в тенях (патч V5a, `0100`)

Пятый шаг плана V (`claude/nanite_lumen_eval.md`): мелкие камни теперь и в картах теней рисуются программным
растеризатором, а не сетками.

* **Кому:** indirect MultiMesh с `software_raster` **и** `indirect_shadow_culling` (E14b). Без отбора по проходам
  тени он рисуется сетками целиком, как раньше.
* **Где:** ортогональные проходы тени — каскады солнца (и луны) и карта объекта E10b (карта судна), в том числе
  перерисовка кэша каскадов E10 (тот же путь, отдельно не проверялось). Прожекторы и omni (перспектива, двухпараболоид) — сетками.
* **Как:** отбор прохода получает ещё одну корзину: экземпляры, у которых ограничивающая сфера не больше 32 текселей
  этого прохода. Их треугольники растеризуются на GPU в compute (`sw_raster.glsl`, режим MODE_SHADOW: только глубина,
  прижатие к ближней плоскости как в шейдере сцены) во временную R32UI размером с прямоугольник прохода. Затем после
  аппаратных рисований прохода один треугольник на прямоугольник (`sw_raster_shadow.glsl`) переносит глубину в карту
  тени с тестом глубины: остаётся ближайшее из обоих путей. Остальные экземпляры рисуются сетками с LOD, как раньше.
  Из сетки берётся первая поверхность (как в V5-T); `vertex()` материала не выполняется.
* **Счётчики** (треугольники, тексели, слишком крупные, у ближней плоскости — сумма по проходам тени кадра) —
  текстура вьюпорта `mariner_swraster` / `shadow_stats` 4×1 R32UI, рядом с `stats` камеры.
* Стенд `bench/split_bench.gd` — новый ключ `shadow_cull=1`: камни отбираются и по проходам тени, в режиме `split`
  мелкие в каскадах рисуются программно (строка `in shadows: …`). Без ключа — как раньше (тени сетками).

### Проверка

* `tests/v5/sw_shadow.gd` (новый): камни только отбрасывают тень (`SHADOWS_ONLY`), картинка — освещённая земля и тени;
  три вида — сетками (эталон), программно, без камней:
  * каскады (1500 камней 2–55 м, 4 каскада на 60 м): тени камней — 6819 пикселей, программно = сетками
    (0 пикселей маски тени отличаются); в проходах тени 282807 треугольников, слишком крупных 0;
  * карта объекта (900 камешков на слое `object_shadow_layers`): 1411 пикселей тени, 0 отличий, 45000 треугольников;
  * контроль: с отключённым переносом глубины теряется треть теней (2294 и 460 пикселей) — то есть их рисует именно
    программный путь; без `software_raster` счётчиков теней нет.
* `sw_split`, `sw_resolve`, `sw_raster` — без изменений. doctest Mariner 187/187.
* Регрессия: Vulkan, 69 сцен (с `v5/sw_shadow.gd`) — без ошибок.
* D3D12: MinGW-сборка под Wine + vkd3d-proton: `sw_shadow_check ok` с теми же цифрами (тексели 461644 против 461634),
  `sw_split_check ok` (ошибки пайплайнов частиц и SDFGI — прежние).
* Скорость на lavapipe не показательна — замер на ПК.

### Проверка на ПК

1. После `0099`. `build_windows.bat tests` — Mariner без падений.
2. `tests\run_e2e.ps1 -Only v5` и `-Only v5 -Driver d3d12` — `sw_shadow_check ok` (и прежние `sw_raster`,
   `sw_resolve`, `sw_split`).
3. **Замер** (из `mariner\tests\v5`):
   `..\..\..\bin\godot.windows.editor.x86_64.console.exe --path . --resolution 1920x1080 -s bench/split_bench.gd -- shadow_cull=1`
   и то же с `--rendering-driver d3d12`. Для сравнения — без `shadow_cull=1` (тени сетками).

## Импорт без ошибки `is_cmdline_mode` (патч `0099`)

При `--import` редактор в конце освобождает `EditorNode`, а отложенные вызовы (обновление документации скриптов в
`EditorFileSystem`, подгрузка кэша документации `EditorHelp`) могут прийти позже. `EditorNode::is_cmdline_mode()` тогда
печатал `Parameter "singleton" is null` и возвращал `false`, и `EditorHelp` запускал поток, который никто не дожидался
(отсюда `A Thread object is being destroyed...`). Теперь без узла редактора функция возвращает `true` (интерфейса нет —
значит, командная строка), без ошибки: документация не грузится, поток не запускается.

Ошибка зависит от времени: на сервере (Linux) не воспроизводится, на ПК — примерно в каждом первом импорте. Проверка
на сервере: сборка, 3 чистых импорта без ошибок, doctest Mariner 9661 / 9661.

### Проверка на ПК

1. `build_windows.bat` (изменён только `editor/editor_node.cpp`).
2. Удалить `tests\v4\.godot` и `tests\run_e2e.ps1 -Only v4` — в `v4__import.log` не должно быть `ERROR` и `WARNING`.

## Подгрузка кластерного LOD (патч V4, `0098`)

Четвёртый шаг «виртуальной геометрии в Forward+» (`claude/nanite_lumen_eval.md`): кластеры сеток (V1–V3) больше не
обязаны целиком лежать в видеопамяти — они подгружаются из памяти в общий пул на GPU по запросам самой выборки.

* **Включение:** `rendering/mesh_lod/cluster_streaming/pool_size_mb` — размер пула в МБ (0 — выключено, как в
  V2 / V3). Читается при старте.
* **Страницы.** Страница — кластеры одной группы DAG, которые эта группа заменяет более грубыми. Корневые кластеры
  поверхности — одна страница, всегда в пуле. Страница может быть в пуле, только если в нём страницы более грубых
  кластеров её группы (они покрывают ту же часть поверхности): они грузятся раньше, а страница вытесняется, только когда
  её не ждёт ни одна более мелкая.
* **На GPU** (выбор кластеров камеры и проходов теней): кластер рисуется, если его страница в пуле и ошибка подходит; если
  он слишком груб, а уточняющая его страница не в пуле, — рисуется он, а страница запрашивается. Выборка помечает
  использованные и запрошенные страницы.
* **На CPU** раз в кадр: пометки читаются асинхронно (с задержкой в кадр-два), запрошенные страницы грузятся (до 8 МБ за
  кадр, вместе с нужными им грубыми), при нехватке места вытесняются давно не использованные. Пока страница едет — на
  месте её кластеров рисуется более грубый предок: срез остаётся без трещин.
* `RenderingServer.cluster_streaming_get_stats()` — размер и заполнение пула, страницы, загружено / вытеснено,
  запросы, неудачные загрузки. `mesh_get_surface()` отдаёт индексы из копии в памяти.
* Пока — только память → видеопамять; чтение страниц с диска — когда сетки перестанут помещаться в память.

### Проверка

* doctest `[Mariner][V4]`: настройка (0 по умолчанию) и метод; Mariner — без падений. Документация совпадает с `--doctool`.
* `tests/v4/cluster_stream.gd` (lavapipe, пул 1 МБ = 262144 индекса): 16 камней по 18688 треуг. с DAG, рядом те же
  сетки без DAG:
  * камень вблизи: в первом кадре 288 треугольников (в пуле только корни), через 30 кадров 16785, отличие от полной
    сетки 0.27 %;
  * восемь камней группы A: 18656 треуг. на экране, отличие 0.68 %, пул 181197 из 262144;
  * восемь камней группы B: пул заполнен (259551 из 262144), страницы A вытеснены (10 страниц), картинка = полным сеткам (0.68 %).
* V2 / V3 (`tests/v2`) — без подгрузки, без изменений. Регрессия: Vulkan, 68 сцен (с `v4/cluster_stream.gd`) — без ошибок.
* D3D12: MinGW-сборка под Wine + vkd3d-proton: `cluster_stream_check ok`, `cluster_shadow_check ok`, те же цифры (ошибки пайплайнов частиц и SDFGI — прежние).

### Проверка на ПК

1. После `0097`. `build_windows.bat tests` — Mariner без падений (изменён `rendering_server.h`: полная пересборка).
2. `tests\run_e2e.ps1 -Only v4` и `-Only v4 -Driver d3d12` — `cluster_stream_check ok`; `-Only v2` — как раньше.
3. Дальше по плану V — V5a–c (растеризатор передан отдельно), затем L3.

## Кластерный LOD в тенях (патч V3, `0097`)

Третий шаг «виртуальной геометрии в Forward+» (`claude/nanite_lumen_eval.md`): у каждого прохода тени свой срез DAG.
До него тень рисовала срез камеры, а сетка, видимая только в тенях, — целиком.

* **Точность — по тексели карты теней прохода:** кластер в срезе, если его ошибка меньше текселя.
  * Ортогональный проход (каскады направленного света): тексель в мировых единицах — срез не зависит от положения камеры,
    кэш каскадов E10 / E10c остаётся верным.
  * Перспективный (прожектор, грани всенаправленного): как у камеры, от источника.
  * Двухпараболоидные проходы всенаправленного света — срез камеры (или вся сетка), как раньше.
* **Отбор** — по боковым плоскостям прохода. Срез получают и сетки, которых камера не видит (они есть в проходах теней).
* **Память:** срезы всех проходов — в одном общем индексном буфере, три шага на GPU: подсчёт индексов каждого запроса
  (поверхность × проход), раздача диапазонов и indirect-команд, запись. Буфер — по полной детализации запросов, не более
  32 млн индексов; запрос, который не поместился, в этом кадре не рисуется и считается (`stats`).
* Счётчики `mariner_cluster_lod` / `stats` теперь 8×1: + треугольники и кластеры проходов теней, запросы, не поместившиеся.

### Проверка

* `tests/v2/cluster_shadow.gd` (lavapipe): большой камень с DAG рядом с той же сеткой без него, тень на грунте:

  | вид | треугольники в проходах теней | расходится пикселей |
  |---|---|---|
  | камень за кадром, в кадре его тень (солнце) | 21688 (2 каскада) | 3 из 40960 |
  | камера дальше (камень в грубом каскаде) | 2332 (1 каскад) | 2 из 40960 |
  | тень прожектора | 9340 | 0 |

  Полная сетка — 18688 треугольников на проход; камера получает 128 (одна консервативная сфера кластера).
* `cluster_lod.gd` — без изменений. Регрессия Vulkan — 67 сцен без ошибок.
* D3D12 (MinGW под Wine): `cluster_shadow_check ok`, `cluster_lod_check ok`, те же цифры (ошибки пайплайнов частиц и
  SDFGI — прежние).

### Проверка на ПК

1. После `0096`. `build_windows.bat tests` — Mariner без падений.
2. `tests\run_e2e.ps1 -Only v2` и `-Only v2 -Driver d3d12` — `cluster_lod_check ok`, `cluster_shadow_check ok`.
3. Дальше по плану — V4 (стриминг страниц кластеров).

## Кластерный LOD на GPU (патч V2, `0096`)

Второй шаг «виртуальной геометрии в Forward+» (`claude/nanite_lumen_eval.md`): DAG кластеров из V1
(`ArrayMesh.build_cluster_lod()`) теперь рисуется — каждый кадр GPU выбирает срез DAG по ошибке на экране.

* **Для чего:** одиночные крупные сетки — скалы, глыбы, обрывы, корпуса судов: плавный LOD без щелчков и без ручных
  LOD-цепочек; миллионы треугольников вблизи, сотни вдали.
* **Когда:** Forward+, `MeshInstance3D` (не MultiMesh, не частицы, не сетка со скелетом), у поверхности есть данные
  `build_cluster_lod()`, один вид. Иначе — как раньше.
* **Как.** После заполнения списков рисования (до предпрохода и теней) compute-проход на каждую такую поверхность,
  которую видит камера, по потоку на кластер:
  * кластер в срезе, если его собственная ошибка на экране (от камеры до его сферы LOD) не больше порога, а ошибка
    группы, которая его заменяет, — больше (ошибки и сферы DAG монотонны: срез без трещин);
  * порог — `Viewport.mesh_lod_threshold` в пикселях (0 — полная детализация);
  * индексы кластеров среза пишутся в собственные индексные буферы поверхности: **список камеры** (кластеры в боковых
    плоскостях вида) и **список теней** (весь срез, чтобы тень совпадала с поверхностью); счёт — в indirect-команды.

  Проходы рисуют поверхность как обычно — её материалом и вершинами, с этими индексами (`draw_list_draw_indirect`).
  Сетка, которая видна только в тенях, рисуется целиком.
* **Счётчики** рендера — именованная текстура `mariner_cluster_lod` / `stats` (R32UI 4×1: треугольники камеры, теней,
  кластеры камеры, теней), читаются из `CompositorEffect`.

### Проверка

* `tests/v2/cluster_lod.gd` (lavapipe): «камень» — смещённая сфера, 18688 треугольников, 305 кластеров DAG — рядом с той
  же сеткой без DAG, солнце с тенями на грунте, попиксельно:

  | вид | треугольников (камера / тени) | расходится пикселей |
  |---|---|---|
  | вблизи, порог 1 пикс. | 4668 / 4668 (25 %) | 57 из 29473 (0.19 %) |
  | вдали | 144 / 144 | 3 из 22784 |
  | порог 0 | 18688 / 18688 | 0 |
  | камень наполовину вне кадра | 4476 / 4668 | 52 из 28394 |

* doctest Mariner 186/186. Регрессия: Vulkan, 66 сцен (с `v2/cluster_lod.gd`) — без ошибок.
* D3D12: MinGW-сборка под Wine + vkd3d-proton: `cluster_lod_check ok`, те же цифры (ошибки пайплайнов частиц и SDFGI — прежние).

### Проверка на ПК

1. После `0095`. `build_windows.bat tests` — Mariner без падений.
2. `tests\run_e2e.ps1 -Only v2` и `-Only v2 -Driver d3d12` — `cluster_lod_check ok`.
3. Дальше — V5a + V3 (тени плотной геометрии), по замеру `split_bench` из `0095`.

## Программный растеризатор: раздел по размеру на экране (патч V5-T3, `0095`)

Третий шаг V5-T (`claude/nanite_lumen_eval.md`): мелкие на экране камни — программно, крупные — сетками, в одном
MultiMesh. Отбор по фрустуму и Hi-Z для программного пути — тот же, что у сеток.

* **Когда:** indirect MultiMesh с `software_raster` и отбором камеры (`RenderingServer.multimesh_set_indirect_view_culling`,
  E25a). Без отбора камеры — как в V5-T2 (весь MultiMesh программно).
* **Как.** Отбор камеры E25a/b/c раскладывает экземпляры по корзинам LOD; у такого MultiMesh появляется ещё одна,
  последняя корзина — экземпляры с ограничивающей сферой не больше 32 пикселей на экране (радиус / расстояние меньше
  предела по проекции камеры и высоте вьюпорта; ортогональная камера — по радиусу). Её получает программный растеризатор
  (уже без того, что за пределами вида, закрыто Hi-Z E25b или вне видимой дальности), остальные корзины GPU рисует
  сетками с их LOD, как раньше. Разрешение буфера видимости читает экземпляры той же корзины.
* У поверхности с `visibility_resolve` теперь есть «двойник» — отдельный элемент списка рисования для разрешения, чтобы
  один MultiMesh давал и сеточные, и программный проходы. Тени — сетками для всех экземпляров, как раньше.

### Проверка

* `tests/v5/sw_split.gd` (lavapipe): 600 камней от 1.5 до 60 м, восемь крупных вблизи, тот же материал
  `visibility_resolve`, три вида:
  * сетками (эталон) и с разделом — отличаются 3 пикселя из 40960 (Vulkan и D3D12);
  * программно без раздела — крупные ближние камни теряют треугольники крупнее 32 пикселей (274 треугольника, 13741 пиксель отличается): поэтому раздел.
* `sw_raster.gd`, `sw_resolve.gd` — без изменений. doctest Mariner 186/186.
* Регрессия: Vulkan, 61 сцена + `v5/sw_raster`, `sw_resolve` (Forward+ и Mobile), `sw_split` — 65/65, ошибок шейдеров нет.
* D3D12: MinGW-сборка под Wine + vkd3d-proton: `sw_split_check ok` и `sw_resolve_check ok` с теми же цифрами, стенд работает (ошибки пайплайнов частиц и SDFGI — прежние).
* Стенд `tests/v5/bench/split_bench.gd`: 100 тыс. камней 2–30 см в радиусе 120 м вокруг камеры, солнце с тенями,
  материал камня считает всё во `fragment()`. Время GPU и CPU вьюпорта: сетками, с разделом, снова сетками (дрейф).
  На lavapipe время не показательно (растеризация на CPU) — замер на ПК.

### Проверка на ПК

1. После `0094`. `build_windows.bat tests` — Mariner без падений.
2. `tests\run_e2e.ps1 -Only v5` и `-Only v5 -Driver d3d12` — `sw_raster_check ok`, `sw_resolve_check ok`,
   `sw_split_check ok`.
3. **Замер** (из `mariner\tests\v5`, редактор Mariner):
   `..\..\..\bin\godot.windows.editor.x86_64.console.exe --path . --resolution 1920x1080 -s bench/split_bench.gd`
   и то же с `--rendering-driver d3d12`;
   для другой плотности — `-- count=300000 tris=400`. Нужны строки `gpu` / `split` / `gpu` и `split_bench done`.

## Программный растеризатор: цвет по буферу видимости (патч V5-T2, `0094`)

Второй шаг V5-T (`claude/nanite_lumen_eval.md`): камни из буфера видимости V5-T1 получают цвет обычным материалом
Godot — со светом, тенями, GI, туманом, как любая непрозрачная поверхность. Раздел по размеру и замер — V5-T3.

* **Включение:** `render_mode visibility_resolve` у spatial-шейдера первой поверхности сетки MultiMesh с
  `software_raster = true` (Forward+). Без него — как в V5-T1: экземпляры только в буфере видимости.
* **Как рисуется.** В предпроходе глубины и в непрозрачном проходе камеры такая поверхность рисуется не сеткой, а
  прямоугольником объекта на экране (два треугольника; прямоугольник считает сам растеризатор — атомики, сведённые по
  рабочей группе). Каждый пиксель берёт из буфера видимости свою поверхность там, где она этого объекта:
  * глубина → `gl_FragDepth` (тест глубины с аппаратной геометрией — как обычно), `VERTEX` — из неё;
  * `NORMAL`, `TANGENT`, `BINORMAL` — нормаль и касательная сетки (растеризатор интерполирует их с учётом перспективы),
    повёрнутые экземпляром и узлом так же, как в вершинном шейдере Godot;
  * `UV` (в т. ч. сжатые), `COLOR` — цвет вершины × цвет экземпляра;
  * квад 2×2 без пикселей объекта отбрасывается сразу, остальные пиксели квада копируют соседа (верные производные для
    мипов) и отбрасываются после `fragment()`.

  Дальше — обычный конвейер: кластерный свет, тени, DDGI / экранные зонды, мокрость, декали, туман, SSAO, Hi-Z.
* **Ограничения.** `vertex()` в этих двух проходах не выполняется (свои varying не заданы, `UV2` и `CUSTOM` — нули):
  трипланар и прочее считать во `fragment()` по `VERTEX` / `NORMAL` и матрицам. Движение экземпляров в векторах
  движения не учитывается (только камеры). Тени, пробы отражений, Mobile и Compatibility рисуют сетку как обычно тем же
  материалом. До 127 таких MultiMesh в кадре; первая поверхность сетки.
* **Растеризатор:** проход данных пишет ещё и атрибуты — текстура `attributes` (RGBA32UI: нормаль и касательная
  октаэдром, UV), `payload` стал RGBA32UI (+ цвет вершины, знак бинормали), номера объектов — с 1. Буфер атрибутов сеток
  тоже читается как storage.

### Проверка

* doctest `[Mariner][V5]`: режим `visibility_resolve` есть и компилируется. Mariner 186/186.
* `tests/v5/sw_resolve.gd` (lavapipe): одни и те же камни (сферы с цветом вершин и экземпляров, неравномерный масштаб,
  частично в грунте) сетками и программно + `visibility_resolve`, тем же шейдером, попиксельно:

  | вид | расходится (> 0.035) |
  |---|---|
  | нормаль | 114 из 5882 (1.9 %) |
  | касательная | 173 из 5882 (2.9 %) |
  | UV | 7 из 5882 (0.12 %) |
  | цвет | 5 из 5882 (0.09 %) |
  | освещённый (солнце с тенями, грунт, туман, два MultiMesh) | 65 из 27298 (0.24 %) |

  Нормаль и касательная расходятся на краях треугольников: аппаратный путь интерполирует их в пространстве вида,
  программный — в пространстве объекта (при неравномерном масштабе это немного разное).
* `tests/v5/sw_raster.gd` — без изменений (0.9994).
* Регрессия: Vulkan, 61 сцена + `v5/sw_raster.gd` + `v5/sw_resolve.gd` (Forward+ и Mobile) — 64/64, ошибок шейдеров нет.
* D3D12: MinGW-сборка под Wine + vkd3d-proton: `sw_resolve_check ok` и `sw_raster_check ok`, те же цифры, что на Vulkan (ошибки пайплайнов частиц и SDFGI — прежние, vkd3d на lavapipe).

### Проверка на ПК

1. После `0093`. `build_windows.bat tests` — Mariner без падений.
2. `tests\run_e2e.ps1 -Only v5` и `-Only v5 -Driver d3d12` — `sw_raster_check ok`, `sw_resolve_check ok`.
3. Дальше — V5-T3: раздел аппаратный / программный путь по размеру на экране, Hi-Z, замер на ПК против сеток.

## Программный растеризатор: буфер видимости (патч V5-T1, `0093`)

Первый шаг V5-T из `claude/nanite_lumen_eval.md` (решение 17.11: растеризатор нужен Terra сейчас — множество мелких
камней на грунте сетками обходится дорого). Здесь — растеризация в буфер видимости; цвет по нему (`render_mode
visibility_resolve`) — V5-T2, раздел по размеру и замер — V5-T3.

**Зачем.** У камня в 2–30 см на экране — единицы пикселей, у его треугольников — доли пикселя. Аппаратный растеризатор
считает такие треугольники квадратами 2×2 и простаивает на их настройке; compute растеризует их напрямую (как Nanite).

* **Включение:** `MultiMesh.software_raster` (`RenderingServer.multimesh_set_software_raster()`), Forward+. Такой
  MultiMesh не рисуется аппаратными проходами камеры (предпроход, цвет), его треугольники растеризует compute до
  предпрохода. Тени — пока аппаратные (для мелких камней по плану — контактные / AO). Mobile и Compatibility рисуют
  его как обычно.
* **Как:** поток на треугольник экземпляра (до 256 MultiMesh в кадре, indirect — число экземпляров из команды
  рисования). Треугольник переводится в экран, отбрасываются пересекающие ближнюю плоскость и крупнее 32 пикселей
  (их рисует аппаратный путь, V5-T3); пиксели обходятся рёберными функциями. Два прохода на 32-битных атомиках —
  одинаково на Vulkan и D3D12:
  1. глубина: `atomicMax` (обратный Z — больше ближе);
  2. данные: где глубина треугольника — сохранённая, пишутся объект, экземпляр, треугольник.
* **Буфер видимости** — именованные текстуры вьюпорта `mariner_swraster`: `depth` (R32UI, биты float глубины, 0 —
  пусто), `payload` (RG32UI: объект << 24 | экземпляр, треугольник), `stats` (4×1: треугольники, пиксели, слишком
  крупные, через ближнюю плоскость). Читаются из `CompositorEffect` (`render_scene_buffers.get_texture(...)`).
* **Сетки:** буферы вершин и индексов всех сеток теперь создаются с правом чтения как storage (раньше — только с RT):
  растеризатор читает позиции (в т. ч. сжатые) и индексы (16 и 32 бита) прямо из них.
* Попутно: порядок членов в XML документации (`Environment`, `RenderingServer`, `MultiMesh`, `CompositorEffect`)
  приведён к выводу `--doctool` — после L1, L2 и GB1 он расходился.

### Проверка

* doctest `[Mariner][V5]`: свойство `MultiMesh`, методы `RenderingServer`. Mariner 185/185.
* `tests/v5/sw_raster.gd` (lavapipe): одни и те же камни (низкополигональные сферы, разные размер и поворот,
  перекрываются) аппаратно — с номером экземпляра цветом — и программно, сравнение по пикселям:
  * 400 камней: покрытие 6676 / 6679 пикселей, тот же экземпляр в 6675 из 6679 (0.9994);
  * 100 тыс. камней (6.1 млн треугольников в кадре): тот же экземпляр в 0.9937 пикселей;
  * в программном вьюпорте GPU MultiMesh не рисует; слишком крупных и через ближнюю плоскость — 0.
* Регрессия: Vulkan, 61 сцена + `v5/sw_raster.gd` — 62/62, ошибок шейдеров нет.
* D3D12: MinGW-сборка под Wine + vkd3d-proton: `sw_raster_check ok`, те же 6676 / 6679 пикселей, 0.9994 (ошибки пайплайнов частиц и SDFGI — прежние, vkd3d на lavapipe).

### Проверка на ПК

1. После `0092`. `build_windows.bat tests` — Mariner без падений.
2. `tests\run_e2e.ps1 -Only v5` и `-Only v5 -Driver d3d12` — `sw_raster_check ok`.
3. Дальше — V5-T2 (`visibility_resolve`: цвет камней обычным материалом Godot по буферу видимости).

## Кластерный LOD: DAG кластеров (патч V1, `0092`)

Первый шаг «виртуальной геометрии в Forward+» из оценки `claude/nanite_lumen_eval.md` (V1–V2): данные и их сборка.
Рисования пока нет — его даёт V2 (выбор кластеров на GPU).

**Зачем.** Скалы, глыбы, обрывы, корпуса вблизи — миллионы треугольников, которым нужен плавный LOD *внутри одной
сетки*: ближняя часть обрыва — полная детализация, дальняя — грубая, без щелчков и без ручных LOD-цепочек.

* **API:** `ArrayMesh.build_cluster_lod()` (для всех индексированных поверхностей из треугольников; генератор камней
  Terra может вызывать его прямо в игре), `ArrayMesh.surface_get_cluster_count(surf_idx)`.
* **Сборка** (как DAG Nanite, по схеме демо `clusterlod` meshoptimizer и Nyx, MIT; код свой):
  1. треугольники режутся на кластеры до 128 (`meshopt_buildMeshlets`);
  2. уровень за уровнем: кластеры уровня делятся на группы по ~8 соседей (`meshopt_partitionClusters`), треугольники
     группы сливаются и упрощаются вдвое с замкнутой границей группы (`meshopt_simplifyWithAttributes`, нормали как
     атрибуты, ошибка в единицах сетки), снова режутся на кластеры;
  3. пока не останется один кластер; группа, которая не упрощается (меньше чем на 15 %), остаётся корнем.
* **Данные кластера** (64 байта): сфера отсечения; своя ошибка и сфера LOD; ошибка и сфера группы, которая его
  заменяет; смещение и число индексов. Кластер рисуется, если его ошибка на экране мала, а ошибка группы-замены —
  нет. Кластеры одной группы делят значения родителя, поэтому любой порог режет DAG ровно один раз — без дыр между
  группами.
* **Хранение:** вершины общие с поверхностью (упрощение пишет индексы в исходные вершины); индексы всех кластеров и
  записи — в `SurfaceData` (`cluster_index_data`, `cluster_data`), сохраняются с сеткой; RD загружает их в буферы
  для V2, GLES3 и dummy держат копию для сохранения.
* **Цена сборки:** сфера на 16.6 тыс. треугольников — 273 кластера за 29 мс; на 263 тыс. — 4291 кластер за 0.44 с.

### Проверка

* doctest `[Mariner][V1]` (3; всего Mariner 184/184):
  * плотная сфера: кластеры ≤ 128 треугольников, ≥ 5 уровней, сфера группы содержит сферы своих кластеров, ошибки
    растут к корням, полная детализация — каждый треугольник один раз, корней мало;
  * срезы при пороге 0 … 10⁶: площадь среза — одна поверхность (0.85…1.01 от исходной), треугольников меньше с
    ростом порога, при 0 — ровно исходные, самый грубый — в 10+ раз меньше;
  * `ArrayMesh`: сборка, поверхность линий пропускается, сохранение через `surfaces` (копия совпадает побайтно).
* Регрессия задетых путей (сетки): `gpu_static`, `gpu_lod`, `gpu_occlusion`, `materials` (Forward+ и Mobile),
  импостеры (и Compatibility), `ddgi`, `pt_smoke` — ok.

### Проверка на ПК

1. После `0091`. `build_windows.bat tests` — Mariner без падений (на сервере 184/184, из них 3 `[V1]`).
2. Дальше — V2: выбор кластеров на GPU для одиночных крупных сеток (скалы, глыбы, корпуса) и тени тем же срезом.

## Отражения: трассированные глянцевые и из экранных зондов (патч L2, `0091`)

Второй пункт оценки «Nanite / Lumen» (`claude/nanite_lumen_eval.md`): зеркальное GI на тех же лучах, что и L1.

**Зачем.** До L2 блик любой поверхности — это небо (радиансная карта), зонды отражения и SSR, где он есть. Мокрая
палуба под надстройкой, металл в трюме, лужа у стены, лакированный борт у причала отражали небо, которого там не
видно, или только то, что есть на экране.

* **Включение:** `Environment.ddgi_reflections_enabled` (нужны экранные зонды L1), `ddgi_reflections_max_roughness`
  (0.5) — до какой шероховатости трассировать. `RenderingServer.environment_set_ddgi_reflections(env, enable, max_roughness)`.
* **Трассированные отражения** (шероховатость до `max_roughness`):
  1. Один луч на 2×2 пикселя (пиксель внутри квадрата меняется каждый кадр), направление — выборка видимых нормалей
     GGX (Heitz 2018) с обрезанным хвостом (смещение выборки, как в SSR Frostbite): иначе редкие далёкие отскоки
     видны точками.
  2. Попадание — как у зондов L1: освещённый цвет прошлого кадра, если точка была на экране, иначе затенение лучей
     DDGI. Промах — радиансная карта неба так же, как её отражает шейдер сцены (совпадает с бликом неба без L2).
  3. Накопление по кадрам: история берётся по перепроекции точки, проверка — по плоскости пикселя (по глубине на
     скользящих углах не работает), история зажимается окрестностью лучей этого кадра (без шлейфов); у гладких
     поверхностей истории меньше.
  4. Фильтр в полное разрешение вдоль поверхности (расстояние до плоскости, нормаль), окно растёт с шероховатостью;
     последние 0.1 до `max_roughness` отражение плавно уходит.
  5. В шейдере сцены — поверх неба и зондов отражения, только в непрозрачном проходе (вода и стекло — своими
     способами); SSR, если включён, — сверху.
* **Шероховатые поверхности** берут блик из экранных зондов вместо неба: радиансные карты зондов L1 (8×8
  направлений), нижняя полусфера дозаполнена зеркально, отфильтрованы по 5×5 соседям на той же плоскости,
  выборка по направлению отражения с октаэдрическим заворотом краёв; у самых шероховатых — к реконструкции из SH.
* **Цена:** при 1080p — ≈0.5 млн отражённых лучей за кадр (лучи только у пикселей не грубее `max_roughness`), плюс три
  прохода на половинном и полном разрешении и ещё две карты зондов.
* **Ограничения:** Forward+ с ray query, один вид; поверхности с `opaque_late` и прозрачные — без трассированных
  отражений. Где у шероховатого пикселя нет подходящего зонда (стык стены и пола), остаётся прежний блик неба.

### Проверка

* doctest `[Mariner][L2]`: свойства, ограничение `max_roughness` (0.05…1), привязка `RenderingServer`. Mariner 181/181.
* `tests/e12/reflections.gd` (lavapipe; глянцевый металлический пол перед освещённой красной стеной, процедурное
  небо, сетка DDGI 4 м):
  * краснота пола перед стеной: L1 −0.215 (небо), L2 4.01 (отражение стены); рядом со стеной отражение неба
    по яркости как без L2 (1.06);
  * кадр к кадру после схождения 0.0057; после движения камеры и возврата — та же картинка;
  * шероховатый пол (0.6): краснота −0.153 → 0.875 (блик из зондов);
  * без стены шероховатый пол совпадает с бликом неба L1 (0…9 единиц sRGB); выключение — снова картинка L1.
* `tests/e12/screen_probes.gd` после L2: краснота у грани 0.119 (было 0.115), кадр к кадру 0.0033.
* Регрессия на Vulkan: 61/61 (Forward+, Mobile, Compatibility; все RT-сцены, G-буфер, декали, провода).
* D3D12 (Wine + vkd3d-proton): `reflections`, `screen_probes`, `ddgi` — ok, числа те же, что на Vulkan.

### Проверка на ПК

1. Патч применять после `0090`.
2. `build_windows.bat tests`, `tests\run_e2e.ps1 -Only e12` и `-Only e12 -Driver d3d12` — `reflections_check ok`.
3. Сцена без V-Sync: время кадра с L1 и с L1 + L2.

## Экранные зонды DDGI (патч L1, `0090`)

Первый пункт оценки «Nanite / Lumen для ландшафтов Decima» (`claude/nanite_lumen_eval.md`, решение 16.11: «окей,
делаем»): динамический GI в духе Lumen HWRT поверх нашей трассировки, без SDF.

**Зачем.** Сетка DDGI (E12) хранит свет с шагом в метры: у куба в 1 м, под развалом борта, в колее, между камнями и
стволами, с подветренной стороны бархана она видит то же, что в метре рядом. Экранные зонды стоят прямо на видимой
поверхности и дают контактный отражённый свет и затенение неба там, где на них смотрят.

* **Включение:** `Environment.ddgi_screen_probes_enabled` (нужны `ddgi_enabled`, `Viewport.raytracing_scene_enabled`,
  один вид). `RenderingServer.environment_set_ddgi_screen_probes(env, enable, size, hysteresis)`.
* **Как работает** (по схеме экранных зондов AMD GI-1.0 / FidelityFX Brixelizer GI, MIT; код написан заново):
  1. **Размещение:** по зонду на плитку `ddgi_screen_probes_size` пикселей (16 или 8) — на случайный пиксель плитки
     с глубиной и нормалью предпрохода (каждый кадр другой; небо пропускается).
  2. **Лучи:** 8×8 мировых октаэдрических направлений на зонд, верхняя полусфера (до 32 лучей), ray query по TLAS.
     Направление дрожит внутри текселя каждый кадр.
  3. **Попадание** берёт освещённый цвет прошлого кадра, если точка тогда была на экране и не закрыта (сравнение
     глубины). Так в зонды попадают все лампы, тени, небо, эмиссия и каждый кадр ещё один отскок. Остальные
     попадания затеняются как лучи DDGI: прямой свет с теневыми лучами + сетки DDGI. Промах — небо; море-плоскость
     DG4 и рассеяние листвы DG-M работают как у DDGI (общая функция `trace_radiance()`).
  4. **Время:** история зонда — зонд прошлого кадра в той же точке поверхности (репроекция, проверка плоскости и
     нормали), смешивание `ddgi_screen_probes_hysteresis` (0.9). Сменилась поверхность — зонд начинает заново.
  5. **SH:** радиансы проецируются в сферические гармоники L1 (вес — телесный угол текселя), фильтр 3×3 по соседям
     на той же плоскости.
  6. **Применение:** шейдер сцены берёт четыре зонда вокруг пикселя (билинейно), каждый — насколько он лежит на
     поверхности пикселя, и кладёт их облучённость поверх DDGI. Где зонда нет (края, только что открывшееся,
     прозрачное перед зондом) — сетки DDGI, как раньше.
* **Цена:** предпроход с нормалями включается принудительно; 1080p при 16 px — 8160 зондов, ≈260 тыс. лучей;
  при 8 px — вчетверо больше. Плюс копия освещённого кадра (RGBA16F) для следующего кадра.
* **Ограничения:** только Forward+ с ray query (Vulkan, D3D12), один вид (без XR); на экране — только диффузный
  свет (зеркальный — L2). То, чего нет в TLAS (трава вне сцены трассировки), лучи не видят — экранный проход по
  Hi-Z для такого добавлю отдельно, если понадобится.

### Проверка

* doctest `[Mariner][L1]` (3): свойства и умолчания, привязка `RenderingServer`, привязка размера к 8/16 и
  ограничение гистерезиса (`Environment` и сервер), сетка зондов покрывает экран.
* `tests/e12/screen_probes.gd` (lavapipe): белая земля, красный куб на солнце, грубая сетка DDGI (шаг 4 м):
  * краснота земли у освещённой красной грани / вдали: DDGI 0.042 / −0.042, с зондами 0.115 / −0.040;
  * кадр к кадру после схождения 0.0028; после движения камеры и возврата — та же картинка;
  * 8 px против 16 px — 0.0027; NaN нет; выключение — снова картинка DDGI.
* Регрессия на Vulkan: 60/60 (Forward+, Mobile, Compatibility; все RT-сцены, G-буфер, декали, провода), после
  правки `direct_diffuse()` RT-сцены ещё раз — 10/10.
* D3D12 (Wine + vkd3d-proton на lavapipe): `screen_probes_check ok` с теми же числами, что на Vulkan; `ddgi`, `sea`, `ship_volume`, `channels`, `flora_proxy`, `ddgi_toggle` — ok.

### Попутно: DDGI на D3D12 стенда

На стенде (D3D12 через vkd3d-proton на lavapipe) DDGI перестал работать ещё до L1: все варианты
`DdgiTraceShaderRD` не создавали конвейер, сцены шли с обычным ambient. Причина — dxil-spirv в vkd3d-proton
переводит цикл по лампам в `direct_diffuse()` (`ddgi_trace.glsl`) с `continue` в невалидный SPIR-V (выход из
selection не через merge; `spirv-val` это подтверждает). Цикл переписан без `continue`, свет тот же (Vulkan-тесты
DDGI с теми же числами). На ПК DXIL идёт в драйвер NVIDIA, так что там этого, вероятно, не было, — но код теперь
проходит оба пути.

### Проверка на ПК

1. Патч применять после патча DG-M параллельной сессии (`raytracing_scattering`): `0090` собран поверх него.
2. Сборка `build_windows.bat tests` — Mariner без падений (на сервере 180/180, из них 3 `[L1]`).
3. `tests\run_e2e.ps1 -Only e12` и `-Only e12 -Driver d3d12` — `screen_probes_check ok`, `ddgi_check ok`.
4. На RTX 2070: время кадра на тестовой сцене со включёнными зондами и без, 16 и 8 px (в логе теста).

## Тонкий G-буфер (патч GB1 `0087`)

Пункт «тонкий G-буфер по требованию» (решение 02.11) — вместе с первым потребителем, декалями поверхности
(GB2 / GB3, решение 14.11: «Нашлось для чего нам может понадобится g-buffer, так что делаем»).

* **Что пишет:** предпроход Forward+ по запросу пишет ещё одну цель RGBA8 рядом с нормалями и шероховатостью:
  * `rgb` — альбедо (квадратный корень; раскодировать `rgb * rgb`);
  * `a` — класс поверхности / 255.
* **Класс поверхности** — что это за поверхность для эффектов (грязь, снег, металл…), 0 — обычная:
  * `BaseMaterial3D.surface_class` (0…255). Это uniform, поэтому смена класса не компилирует новый шейдер;
  * встроенная `SURFACE_CLASS` (int, fragment) в своих шейдерах.
* **Кто запрашивает:**
  * `CompositorEffect.needs_gbuffer` (`RenderingServer.COMPOSITOR_EFFECT_FLAG_NEEDS_GBUFFER` = 32);
  * декали поверхности (GB2).

  При запросе предпроход включается принудительно. Текстура — `render_scene_buffers.get_texture("forward_clustered",
  "gbuffer")` в обратных вызовах после предпрохода, копируемая.
* **Варианты шейдера** с G-буфером — своя группа, компилируются при первом запросе: без запроса кадр не платит.
* **Ограничения:**
  * с 3D MSAA буфер сводится средним, поэтому класс точен только вдали от стыков поверхностей;
  * с VoxelGI G-буфер идёт третьей целью;
  * Mobile и Compatibility — без G-буфера (`SURFACE_CLASS` там объявлена и ничего не делает).

### Проверка

* doctest `[Mariner][GB1]` (3): встроенная, параметр материала (без класса — ни строчки в коде; смена класса — тот же
  шейдер), флаг эффекта.
* `tests/gb/gbuffer.gd`:
  * без запроса текстуры нет;
  * с запросом: альбедо (0.799, 0.248, 0.101) при заданном (0.8, 0.25, 0.1); классы 7 (`surface_class`) и 200
    (`SURFACE_CLASS`) у всех 4548 покрытых текселей, небо — 0;
  * MSAA ×4: неточны 238 текселей на стыках с небом;
  * Mobile / Compatibility — буфера нет.

## Декали поверхности (патч GB2–GB3 `0088`)

Следы, колеи, воронки, которые меняют под собой **высоту (свет), мокрость, шероховатость и цвет** любой поверхности.

**Почему не стоковые декали Godot.** Они кластерные: тысячи следов не влезают в лимиты кластеров, перекрывающиеся
колеи не складываются в одну высоту, мокрости и отклика по виду поверхности нет. Здесь схема «буфер декалей» (как
DBuffer в UE): свой проход между предпроходом и проходом цвета, результат применяет проход цвета.

* **Декаль** — сетка-коробка (`BoxMesh` 1×1×1, масштаб — размер) с материалом `render_mode surface_decal` (Forward+).
  В обычных проходах и тенях такая сетка не рисуется. Отбор, LOD и MultiMesh работают как у обычной геометрии, поэтому
  тысячи следов рисуются одним вызовом.
* **Что видит декаль** (для каждого пикселя поверхности под коробкой):
  * `DECAL_POSITION` — точка в коробке (−0.5…0.5; за коробкой ничего не рисуется). Текстуру следа удобно брать по
    `DECAL_POSITION.xz + 0.5`;
  * `DECAL_SURFACE_CLASS`, `DECAL_SURFACE_ALBEDO`, `DECAL_SURFACE_NORMAL` — класс, альбедо и нормаль поверхности
    (тонкий G-буфер и нормали предпрохода);
  * `VERTEX`, `NORMAL`, `VIEW` — тоже поверхностные.
* **Что декаль добавляет:**
  * `DECAL_HEIGHT` — высота в метрах; высоты перекрывающихся декалей **складываются**;
  * `DECAL_WETNESS` — мокрость;
  * `DECAL_ROUGHNESS` — сдвиг шероховатости;
  * `ALBEDO` по `ALPHA` — цвет поверх поверхности.

  Отклик по виду поверхности пишется в самой декали, по `DECAL_SURFACE_CLASS`: грязь проминается и мокнет, металл
  только меняет блеск, скала — ничего.
* **Проход цвета** (все непрозрачные материалы, включая свои шейдеры) применяет буфер декалей:
  * цвет;
  * мокрость — по физике G4: пористое темнеет, плёнка воды сглаживает;
  * шероховатость;
  * **нормаль по наклону накопленной высоты** — градиент поверхности по экранным производным (Mikkelsen 2010); из двух
    разностей в 1 пиксель берётся меньшая, чтобы не захватывать соседа через край.

  Без декалей в кадре ничего не читается.
* **Буфер:** `forward_clustered/surface_decals_0` (RGBA16F: высота, мокрость, сдвиг шероховатости — сложение) и
  `surface_decals_1` (RGBA8: альбедо поверх чёрного, доля).
* **Ограничения:**
  * настоящего смещения геометрии из экранного буфера нет — колея видна светом, мокростью и цветом;
  * нормали предпрохода (SSR, SSAO) декали не видят: они рисуются после предпрохода;
  * только один вид (не VR), не в отражениях-зондах и не под трассировщиком пути;
  * Mobile и Compatibility коробки не рисуют вовсе.

### Проверка

* doctest `[Mariner][GB2]`: встроенные (что читается и что пишется), шейдер-декаль компилируется.
* `tests/gb/decals.gd` — пол из двух половин, «грязь» (класс 3) и «металл» (класс 9), солнце с +z под 25°; поперёк
  пола колея, плюс маленькая декаль −2 см в середине грязи:
  * **буфер:** у грязи в центре высота −0.169 (обе декали, ждём −0.17), мокрость 0.994; у металла высота 0,
    шероховатость −0.596; вне коробок — 0;
  * **цвет:** колея на грязи темнее (0.297 против 0.467 без декалей);
  * **нормаль:** склон колеи к солнцу 0.442, от солнца 0.265; без декалей 0.471 / 0.463;
  * MSAA ×4 — те же числа;
  * Mobile / Compatibility: картинка с коробками и без совпадает (разница 0).
* D3D12 (Wine) — те же числа. Регрессия Linux — без ошибок.

### Проверка на ПК

1. `build_windows.bat tests` — Mariner 179/179.
2. `tests\run_e2e.ps1 -Only gb`, затем то же с `-Driver d3d12` и с `-Method mobile` — ждём `gbuffer_check ok` и
   `decals_check ok`.

## Кайма на Mobile, порог селектора (патч AA4 `0086`)

Хвосты плана «AA: аналитическое сглаживание» после AA1–AA3 (решение 13.11: «давай первые два сделаем, terra потом»).

* **Кайма альфа-выреза на Mobile.** `ALPHA_ANTIALIASING_FRINGE` / `render_mode alpha_fringe` теперь работает и в
  рендере Mobile, как в Forward+:
  * полностью покрытая середина — в непрозрачном списке;
  * та же поверхность попадает в прозрачный список, где край смешивается без записи глубины и без записи альфы цвета;
  * вдали доля — сама альфа мипа;
  * тени — обычный порог.
  
  Устроено через бит специализации `alpha_fringe_pass` (`packed_1`, бит 31, был свободным). Compatibility — по-прежнему
  обычный порог.
* **Порог селектора.** Переход от заострённого края к альфе мипа теперь идёт на уровнях мипа **0…2** (было 0.5…1.5),
  то есть начинается, когда тексель маски становится меньше пикселя. Это и есть выбор «по размеру на экране» из плана:
  уровень мипа = log2(текселей маски на пиксель).
  * **Стенд, 1080p, ошибка доли на краях:**

    | диапазон мипа | листья | куст | трава |
    |---|---|---|---|
    | 0.5…1.5 (было) | 0.083 | 0.111 | 0.109 |
    | **0…2 (стало)** | **0.079** | 0.111 | 0.109 |
    | −0.5…2.5 | 0.077 (край мягче уже при увеличении) | 0.111 | 0.109 |
    | 2…3 (позже) | 0.087 | — | 0.109 |
    | 3.5…4.5 | 0.096 | — | 0.110 |

  * Позже переходить хуже: крупный лист с маской 256 вдали теряет точность доли. Куст и трава к порогу почти не
    чувствительны. Отдельный параметр «размер детали» в материал не добавлен: на стенде он ничего не даёт.
  * Свой диапазон по-прежнему задаётся встроенной `ALPHA_FRINGE_FAR` в шейдере.
* **Mobile на стенде:** листья 0.079, трава 0.109 — ровно как Forward+.
* **Провода движка на стенде (AA3):** `wire_antialiasing` на сцене 3 — 0.042, мерцание 0.387; совпадает со стендовым
  шейдером Перссона до третьего знака, с крышками цилиндра — так же.

### Проверка

* doctest `[Mariner][AA4]`: бит `alpha_fringe_pass` Mobile — бит 31 `packed_1` (так его читает шейдер), не задевает
  остальные поля.
* `tests/aa/fringe.gd` теперь проверяет кайму и на Mobile: лист — 639 пикселей края при той же площади (Forward+ 640);
  трава — дальняя полоса 2260 против 904 у обычного порога. Compatibility — ровно обычный порог. D3D12 (Wine) — ok.
* Регрессия Linux — без ошибок.

### Проверка на ПК

1. `build_windows.bat tests` — Mariner 175/175.
2. `tests\run_e2e.ps1 -Only aa` и `-Only aa -Driver d3d12` — `fringe_check ok`, `wires_check ok`.
3. `tests\run_e2e.ps1 -Only aa -Method mobile` — то же на Mobile (новый ключ `-Method`: `--rendering-method` для
   обычных сцен).

## Сглаженные провода (патч AA3 `0085`)

Третья часть плана «AA: аналитическое сглаживание»: тонкие цилиндры (такелаж, леера, провода, антенны) тоньше
пикселя рвутся в точки и мерцают — TAA и DLAA их не спасают (стенд, сцена 3).

* **Как включить:** `BaseMaterial3D` с `transparency = ALPHA` → `wire_antialiasing = true`. Сетка — цилиндр вдоль
  локальной оси Y (`CylinderMesh`, такелаж из `CylinderMesh` или своя сетка с осью по Y).
* **Что делает (провода Перссона, Emil Persson «Phone-wire AA»):**
  * В вершинном шейдере радиус переводится в пиксели на расстоянии вершины. Тоньше полпикселя провод
    рисуется шириной в полпикселя, а недостающая толщина уходит в прозрачность (`wire_fade` = настоящий радиус /
    нарисованный): сумма яркости по сечению та же, разрывов нет.
  * Сечение поворачивается к камере и расширяется на 0.75 пикселя; во фрагменте — аналитическое покрытие пикселя
    по расстоянию до оси (`clamp(r − |u| + 0.5, 0, 1)`). Край мягкий без MSAA и истории.
  * Тени — исходная геометрия. Ортографическая камера поддерживается.
  * Все три рендера (Forward+, Mobile, Compatibility).
* **Стенд (сцена 3, провода 0.2…3 пикс., ПК 1080p):** ошибка доли на краях: без AA 0.302, TAA 0.206 (провода 0.2–0.5 пикс.
  стираются), FSR 3.1 0.115, DLAA 0.054, MSAA ×8 0.057 (1.9 мс), **провода Перссона 0.042, мерцание 0.39 (0.36 мс)**.

### Проверка

* doctest `[Mariner][AA3]`: без прозрачности кода проводов нет, с `ALPHA` — варьинги, защита прохода теней,
  полпикселя, `abs(PROJECTION_MATRIX[1][1])` (в RD матрица перевёрнута по Y), шейдер компилируется.
* `tests/aa/wires.gd` (`wires_check ok`): 4 наклонных провода 0.3 / 0.7 / 2 / 3 пикс. Яркость на столбец совпадает
  с обычным (0.314 / 0.706 / 2.018 / 3.154 против 0.314 / 0.709 / 2.005 / 3.005), разрывов у провода 0.3 пикс.: 302 → 0,
  частичных пикселей у 2 пикс.: 0 → 800. Forward+, Mobile, Compatibility (там смешивание в 8-битном sRGB —
  тест меряет в нём же) и D3D12 (Wine).
* Регрессия Linux — без ошибок.

### Проверка на ПК

1. `build_windows.bat tests` — Mariner 174/174.
2. `tests\run_e2e.ps1 -Only aa` и `-Only aa -Driver d3d12` — `fringe_check ok`, `wires_check ok`.

## Маска альфы — поле расстояний, фоторежим (патч AA2 `0084`)

Идея пользователя 13.11: «для фотомода особенно можно будет задействовать векторные маски для травы и листочков».

* **Зачем:** трассировка пути сама усредняет много лучей на пиксель — сглаживание там не проблема, проблема — **форма
  контура** при увеличении: альфа-тест по билинейной альфе 256 даёт ломаный край, и острые зубцы листа скругляются.
  Поле расстояний (SDF) даёт гладкий контур при любом увеличении; многоканальное (MSDF, медиана трёх каналов) держит
  ещё и острые углы.
* **Как включить:** материал с прозрачностью (обычно `ALPHA_SCISSOR`, можно с `Fringe` из AA1) →
  `alpha_mask_mode = MSDF` (или `SDF`) и `alpha_mask_texture`. Маску печём из альфы:
  `BaseMaterial3D.bake_alpha_mask(image, Vector2i(128, 128), BaseMaterial3D.ALPHA_MASK_MSDF, 4.0)` — источник в
  несколько раз крупнее маски (лист 2048 → MSDF 128); потом `generate_mipmaps()` и `ImageTexture`.
  * Запекание: контур по альфе 0.5 (marching squares), упрощение (Дуглас — Пекер), углы > 40°, раскраска рёбер и поле —
    **msdfgen** (MIT, уже есть в Godot для шрифтов). Кодировка: `0.5 + расстояние / (2 · range)`, внутри больше 0.5.
  * Растр, трассировка пути, DDGI и ReSTIR (тени ламп) проверяют одну и ту же маску.
  * С `Fringe` селектор по мипу для поля расстояний выключен (поле — не доля покрытия): для дальней тонкой травы
    оставлять альбедо-альфу.
* **Стенд (макро-лист ~1000 пикс., 4-кратное увеличение текстуры 256, накопление 64 сдвигов — как фоторежим),
  отклонение контура от эталона 4096:**

  | маска | пильчатый лист | перистый |
  |---|---|---|
  | альфа 256 (64 КБ) | 0.30 пикс., зубцы скруглены | 0.22 |
  | SDF 128 (16 КБ) | 0.45, углы скруглены | 0.24 |
  | **MSDF 128 (48 КБ)** | **0.26, зубцы острые** | 0.25 |
  | MSDF 64 | 1.1 — мало для зубцов в 1–2 текселя | 0.98 |

  Трассировка пути (`pt_mask.gd`, 480×270): альфа 256 — 0.254 пикс., MSDF 128 — 0.218.
* Данные материала для лучей: `RT_MaterialData` 96 → 112 байт (`alpha_mask_texture_idx`, флаг `RT_MAT_FLAG_ALPHA_MSDF`).

### Проверка

* doctest `[Mariner][AA2]` (2): поле круга (расстояние у контура ±0.15 текселя, площадь 1 %), углы квадрата
  (MSDF < 2 % ошибок и лучше SDF), ошибки входа; код материала для SDF / MSDF / с `Fringe`.
* `tests/e12/pt_mask.gd` (`pt_mask_check ok`): трассировка пути читает маску MSDF, контур не хуже альфы 256.
* Регрессия Linux и сцены трассировки — без ошибок.

### Проверка на ПК

1. `build_windows.bat tests` — Mariner 173/173.
2. `tests\run_e2e.ps1 -Only e12,aa` и то же с `-Driver d3d12` — `pt_mask_check ok`, `fringe_check ok`.

## Аналитический край альфа-выреза (патч AA1 `0083`)

Решение 13.11 (пользователь): по итогам стенда сглаживания тонкого (`mariner/aa_bench`, план «AA: аналитическое
сглаживание») — делать в движке кайму с селектором; тип маски (SDF / MSDF, фоторежим) и провода — следом.

* **Как включить:** материал с `transparency = ALPHA_SCISSOR` → `alpha_antialiasing_mode = Fringe`
  (`BaseMaterial3D.ALPHA_ANTIALIASING_FRINGE`). В своём шейдере — `render_mode alpha_fringe` и
  `ALPHA_SCISSOR_THRESHOLD`; по желанию `ALPHA_FRINGE_COORDINATE` (координата текселя маски, `UV * textureSize`)
  и `ALPHA_FRINGE_FAR` (диапазон уровней мипа перехода, по умолчанию 0.5…1.5).
* **Что делает:** доля пикселя — альфа, заострённая на пороге: `(alpha − порог) / fwidth(alpha) + 0.5`.
  * Полностью покрытая середина рисуется непрозрачно — предпроход глубины, цвет, векторы движения, SSAO/GI как обычно.
  * Та же поверхность попадает и в прозрачный проход: пиксели края (0 < доля < 1) смешиваются с тем, что за ними,
    без записи глубины. Кайма пишет векторы движения и не трогает альфу цветового буфера (реактивную маску FSR).
  * Вдали (маска уменьшена дальше уровня мипа 0.5…1.5) доля — сама альфа мипа (среднее покрытие): тонкое вдали
    (трава у горизонта) больше не исчезает — у порога 0.5 оно пропадало у всех, включая DLAA.
  * Тени — обычный порог.
  * Mobile и Compatibility: обычный альфа-вырез (встроенные объявлены, шейдеры компилируются).
* **Стенд (1080p, ошибка доли на краях / мерцание):**

  | | TAA | FSR 3.1 | DLAA (ПК) | кайма | кайма + FSR 3.1 |
  |---|---|---|---|---|---|
  | листья | 0.140 / 4.7 | 0.101 / 3.3 | 0.080 / 1.6 | 0.083 / 1.7 | **0.058 / 2.0** |
  | куст | 0.151 / 4.9 | 0.131 / 4.0 | 0.108 / 1.9 | 0.111 / 2.9 | **0.078 / 2.5** |
  | трава | 0.248 / 13.6 | 0.217 / 9.5 | 0.183 / 4.8 | 0.109 / 11.3 | **0.086 / 5.7** |

  Цена на RTX 2070: куст 0.55 мс (без AA 0.45, DLAA 5.2), трава 2.5 мс (без AA 1.1) — дальняя трава вся идёт
  смешиванием. В движении кайма держит точность (TAA: 0.140 → 0.255).
* Попутно: стоковое alpha to coverage в Godot применяет долю дважды (маска MSAA и смешивание в прозрачном проходе) —
  край тоньше; режим `Alpha Edge Clip` (`..._AND_TO_ONE`) честнее. Порог края A2C = порог отсечения +
  `alpha_antialiasing_edge` (для Golus — 0).

### Проверка

* doctest `[Mariner][AA1]` (2): встроенные, компиляция `render_mode alpha_fringe`, код `BaseMaterial3D` (только с
  альфа-вырезом, не путь A2C). Linux 168/168, Windows-сборка 171/171.
* `tests/aa/fringe.gd` (`fringe_check ok`): крупный лист — 637 пикселей края при той же площади (у порога — 0); трава —
  дальняя полоса 2264 против 904 у порога; движущийся лист с TAA — край на месте. Mobile / Compatibility — ровно
  обычный порог. D3D12 (Wine) — те же числа.
* Регрессия Linux (48 сцен, все рендеры) — без ошибок.

### Проверка на ПК

1. `build_windows.bat tests` — Mariner 171/171.
2. `tests\run_e2e.ps1 -Only aa` и `-Only aa -Driver d3d12` — `fringe_check ok`.
3. Стенд: `mariner\aa_bench\run_aa.ps1 -CostOnly` — теперь и `std_fringe` (материал движка) в цене.

## Хвосты G5a, G6, G7 (патчи G5d `0067`, G6b `0068`, G7c `0069`)

### G5d — шторы и жалюзи

* Раньше все окна были голые (шторы — только если нарисованы в картинках атласа).
* **`BaseMaterial3D.interior_curtains`** и **`interior_blinds`** — доля окон со шторами и с жалюзи (по случайному
  числу окна), **`interior_curtain_color`** — их цвет. Плоскость в 15 см за стеклом:
  * шторы задёрнуты с двух сторон на случайную ширину (от 12.5 % с каждой стороны до закрытых), со складками;
  * жалюзи опущены сверху на случайную высоту (от четверти до всего окна), ламели более или менее закрыты;
  * подсвечены комнатой за ними: дневной яркостью и лампами, если окно горит.

### G6b — PlanarReflection3D в редакторе, отсечение вне кадра

* **Гизмо**: прямоугольник зеркала (`size`) с ручками ширины и глубины (с отменой) и нормаль.
* **Превью в редакторе** камерой последнего активного 3D-вида. Превью меняет только то, что рисуется (слой поверхностей
  и текстуру через RenderingServer), но не узлы и не материалы — сцена сохраняется как была.
* **`is_in_view(camera)`**: прямоугольник зеркала хотя бы частью в пирамиде камеры. Зеркало вне кадра отражение не
  рисует — проход экономится.

### G7c — мип смещения

* **`MeshTessellator.get_displacement_texture_lod(mesh, material, edge_length)`** (static): мип, где примерно один
  тексель на ребро: текселей на метр — по площади UV (с `uv1_scale`) к площади треугольников. Более мелкие тексели,
  чем вершины, дают мерцание. −1, если смещения нет.
* **Tessellate Mesh...** в редакторе ставит его в `displacement_texture_lod` используемого материала (в том же действии
  с отменой).
* Исправление G7b: модуль VisualShader перечисляет классы двух новых узлов, иначе doctool уносил их страницы из модуля.

### Не делаем

* G5c, «полость, которую не видит ни одна грань» (закрытый двор, ниша под крышей) — это предел визуальной оболочки:
  по пяти видам такую полость не отличить от сплошного. Лечится только моделью ближе (LOD) или другим импостером
  (октаэдрическим) — он в списке хвостов.

### Проверка

* doctest `[Mariner][G5d]`, `[G6b]`, `[G7c]`: свойства и пределы, код интерьера компилируется; `is_in_view` (в кадре,
  отвернулись, только край в кадре, мелкое зеркало сбоку); мип: 256 текселей на 2 м и ребро 1/16 м → мип 3, ребро
  короче текселя → 0, `uv1_scale` ×2 → 4, без смещения → −1. Mariner 157/157.
* `mariner/tests/g/interior.gd`, шаг 6 (все три рендера): шторы во всех 8 окнах — у края каждого цвет шторы, а не стена
  комнаты; жалюзи во всех 8 — у верха не потолок.
* `mariner/tests/g/planar_reflection.gd`, шаг 5: камера отвернулась от зеркала — отражение не рисуется; повернулась
  обратно — рисуется.
* Регрессия на lavapipe, 36 сцен зелёные. Серия 0001–0069 накладывается.

### Проверка на ПК

1. Сборка (меняется `material.h` — почти полная), `build_windows.bat tests` — Mariner 157/157.
2. `tests\run_e2e.ps1 -Only g` — 11 сцен ok.
3. На глаз:
   * фасад с интерьерами: `interior_curtains` 0.3, `interior_blinds` 0.2 — часть окон со шторами и жалюзи, ночью
     горящие светятся сквозь них;
   * `PlanarReflection3D` в сцене: рамка и ручки, отражение видно прямо в редакторе; сохранить сцену — в `.tscn` нет
     текстуры отражения и изменённых слоёв;
   * Tessellate Mesh на палубе с Displacement — `displacement_texture_lod` в материале выставлен сам.

## Возможности форка в VisualShader (патч G7b, `0066`)

* Хвосты G4, G4b, G6 и G7: то, что получили `BaseMaterial3D` и язык шейдеров, теперь и узлами VisualShader.
* **`VisualShaderNodeDisplace`** (вершинный шейдер, Textures/Functions): `VERTEX + normalize(NORMAL) × (высота −
  midlevel) × scale`; высота — красный канал карты на порту-сэмплере (подключить параметр текстуры) по UV (по
  умолчанию — UV сетки) и мипу `lod`. Выход — во Vertex. Сетку дробить `MeshTessellator`.
* **`VisualShaderNodeHeightNormal`** (фрагментный шейдер): нормаль поверхности, поднятой картой высот, попиксельно —
  градиент высоты по поверхности (Миккельсен) из экранных производных `VERTEX` и UV, наклон по текселю или следу
  пикселя. Выход — в Normal. С Displace рельеф освещается с разрешением текстуры; без него — бамп без касательных.
  Изнанка двусторонних материалов видит нормаль развёрнутой.
* Выход **Reflection** (vec4, фрагментный шейдер) — `REFLECTION` из G6. Добавлен в конец: ресурсы хранят номер порта.
* Входы **wetness** (`WETNESS`) и **snow** (`SNOW`).
* Карта высот не подключена — вершина и нормаль остаются как есть.

### Проверка

* doctest `[Mariner][G7b]` ×2: входы и их имена в шейдере; Reflection после прежних портов; граф с Displace,
  HeightNormal, snow, wetness и Reflection даёт компилирующийся код; без подключённых карт — тоже. Mariner 154/154.
* `mariner/tests/g/displacement.gd`, новый шаг 4: VisualShader с Displace и HeightNormal на раздробленной плоскости —
  силуэт горба есть, склон к свету 0.465 против 0.001 (все три рендера).
* Регрессия на lavapipe, 36 сцен зелёные. Серия 0001–0066 накладывается.

### Проверка на ПК

1. Сборка (меняется только модуль visual_shader), `build_windows.bat tests` — Mariner 154/154.
2. `tests\run_e2e.ps1 -Only g` — 11 сцен ok, в `displacement` есть строка «VisualShader».
3. В редакторе VisualShader: Add Node → Textures/Functions → Displace / HeightNormal; Input → Wetness / Snow; у
   Output — порт Reflection.

## Снег (патч G4b, `0065`)

* Хвост G4: снег тем же способом, что мокрость (стадия Snow в CryEngine, реализация своя). Заодно мокрость и снег
  заработали в Compatibility (раньше `WETNESS` там был 0).
* **`Environment.snow`** (`RS.environment_set_snow`): снег на мире, 0 — нет, 1 — глубокий; задаёт погода игры. В
  шейдерах — встроенная `SNOW` фрагментного шейдера (вектор погоды сцены, `.y`).
* **`BaseMaterial3D.snow_enabled`**, `_amount`, `_color`, `_roughness`, `_max_slope`, `_relief`:
  * количество = `SNOW` × `snow_amount` × (1 − `OVERHEAD_COVER`): под навесом снега нет;
  * снег лежит на том, что смотрит вверх, по нормали с деталью карты нормалей — верхние грани досок и кирпичей
    первыми; на ровном — полностью, круче `snow_max_slope` (55°) — нет; при малом снеге — только присыпка;
  * с картой высот низины заполняются первыми (`snow_relief`): щели между досками, швы мостовой;
  * снег — свой цвет и шероховатость (0.8), не металл, сглаживает карту нормалей;
  * идёт после мокрости (снег покрывает мокрое); у unshaded-материалов тоже белеет.
* **Compatibility:** в UBO сцены добавлен вектор погоды — `WETNESS` и `SNOW` работают во всех трёх рендерах. В 8-битном
  вьюпорте этот рендер считает свет в пространстве sRGB (так в стоке), поэтому его отношения — по значениям картинки.
* Мелочь: экранирование «>» в `MeshTessellator.xml` после doctool.

### Проверка

* doctest `[Mariner][G4b]` ×2: `Environment.snow` и пределы, метод RS, `SNOW` только во фрагменте; код материала
  компилируется — без карт, с картой нормалей (деталь и сглаживание), с картой высот, после мокрости, в unshaded.
  Mariner 152/152.
* `mariner/tests/g/snow.gd` (новая, все три рендера), тёмные unshaded-поверхности:
  * снег 0 — голо; снег 1 — пол и склон 45° белые (0.997), склон 70° голый, под навесом голо (Forward+; в Mobile и
    Compatibility карты сверху нет — там бело);
  * снег 0.15 — присыпка (0.45);
  * снег 0.25 на карте высот: низина 0.975, возвышение 0.622.
* `mariner/tests/g/wetness.gd` теперь и в Compatibility: открытое 0.725, лужа 0.614.
* Регрессия на lavapipe, 36 сцен зелёные. Серия 0001–0065 накладывается.

### Проверка на ПК

1. Сборка (меняются заголовки RS и `material.h` — сборка полная), `build_windows.bat tests` — Mariner 152/152.
2. `tests\run_e2e.ps1 -Only g` — 11 сцен ok, новая `snow`; `wetness` — и с `--rendering-driver opengl3`.
3. На глаз: в материале палубы и крыш `snow_enabled`, в окружении `snow` 0.2 → 1: сначала присыпка в щелях досок и на
   верхних гранях, потом сплошь; на бортах (вертикаль) снега нет, под навесом рубки — сухо.

## Тесселяция и смещение (патч G7, `0064`)

* Настоящее смещение (displacement) во всех рендерах и API — Forward+, Mobile, Compatibility; Vulkan, D3D12, Metal,
  OpenGL — без аппаратных шейдеров тесселяции (их нет в ShaderRD и в Metal). Сетка дробится один раз (инструментом
  или в коде), вершинный шейдер смещает её, LOD огрубляют её с расстоянием. Идея как в CryEngine, код свой.
* **`BaseMaterial3D.displacement_enabled`**, `_texture`, `_scale` (метры), `_midlevel`, `_texture_lod`. Вершины
  сдвигаются вдоль нормали на `(h − midlevel) · scale`, где h — красный канал карты высот по UV (с учётом
  `uv1_scale` / `uv1_offset`). Карта читается в вершинном шейдере с фиксированного мипа `_texture_lod` (производных по
  экрану там нет; поднять, если вершины реже текселей). С биллбордами и triplanar смещения нет.
* **`displacement_normal`** (по умолчанию вкл.). Нормаль смещённой поверхности считается попиксельно: градиент высоты
  по поверхности (метод Миккельсена) на несмещённой поверхности, в пространстве объекта; наклон берётся по текселю или
  по следу пикселя, что больше. Рельеф освещается с разрешением текстуры, тоньше вершин, — и на грубой сетке тоже.
  Карта нормалей ложится поверх. У двусторонних материалов изнанка видит нормаль развёрнутой.
* **`MeshTessellator`** (RefCounted), `tessellate(mesh, material_override)`:
  * дробит треугольные поверхности, пока ни одно ребро не длиннее `target_edge_length`. Каждый раз режется самое
    длинное ребро — посередине, вместе с обоими соседними треугольниками, поэтому нет T-стыков и щелей, в том числе на
    UV-швах;
  * новые вершины получают все атрибуты по своему месту в исходном треугольнике: UV, UV2, нормали, касательные, цвета,
    custom-каналы, веса костей, blend shapes; материалы и имена поверхностей сохраняются;
  * треугольники нулевой площади (веера на полюсах UV-сферы) выбрасываются; другие примитивы копируются как есть;
  * `max_triangles` (2 000 000 на всю сетку) останавливает дробление с предупреждением;
  * `phong_enabled`, `phong_shape` (0.75): Phong-тесселяция (Boubekeur, Alexa 2008) — новые точки поднимаются на
    касательные плоскости углов, грубая гладкая сетка округляется. Жёсткие рёбра (где нормали разделены) остаются
    прямыми, плоские грани — плоскими;
  * `generate_lods`: LOD упрощаются по форме, которую сетке даёт смещение материала поверхности (или
    `material_override`). Вершины остаются те же, меняются только индексы, поэтому упрощатель держит вершины там, где
    рельеф. `get_displaced_vertices()` (static) — та же форма на CPU;
  * смещённая сетка получает `custom_aabb` с запасом на смещение, чтобы её не отсекало.
* **В редакторе**: MeshInstance3D → Mesh → **Tessellate Mesh...** — длина ребра, Phong, LOD; отменяется. Берёт
  `material_override` узла (или override первой поверхности, если она одна).
* Цена: треугольников столько, сколько даёт длина ребра (4×4 м по 5 см — 33 тыс.), LOD снимают их с расстоянием.
  Смещение вершин и нормаль — четыре лишних чтения карты на пиксель.
* Не делает: адаптивное дробление по камере каждый кадр (это LOD), смещение вдоль швов с разными UV одинаково (если
  карта на шве не совпадает — щель, как и в любом displacement).

### Проверка

* doctest `[Mariner][G7]` ×5:
  * код материала: смещение после `uv1_scale`, нормаль, компилируется; без нормали; с triplanar и биллбордом смещения
    нет;
  * плоскость 2×2 м до 0.1 м: все рёбра ≤ 0.1, площадь 4, нет T-стыков и неманифолдных рёбер, UV / нормаль /
    касательная по месту, обход не перевёрнут, `max_triangles` держит;
  * сфера 8×4 до 4 см: замкнута с Phong и без; среднее отклонение от сферы 0.032 → 0.009 с Phong; куб с Phong остаётся
    кубом;
  * LOD по смещённой форме: вершины в LOD собираются на горбе (доля 0.07 → 0.36), у плоской — нет (≤ 0.07); вершина
    горба на CPU поднята на 0.5; AABB вмещает смещение;
  * blend shape, веса костей, материал и имя поверхности переносятся.
  * Mariner 150/150.
* `mariner/tests/g/displacement.gd` (новая, все три рендера). Плоскость 4×4 м, раздроблена до 5 см, горб 1 м в карте
  высот:
  * сбоку: без смещения над плоскостью пусто, со смещением виден силуэт горба;
  * точечный свет сбоку: склон к свету ярче (Forward+ 0.185 / 0.000), так же на плоскости из двух треугольников
    (0.203 / 0.000) — нормаль попиксельная; без `displacement_normal` склоны одинаковы (0.106 / 0.098);
  * при `mesh_lod_threshold` 40 LOD по смещённой форме держат горб, LOD плоской сетки его теряют.
* Регрессия на lavapipe, 32 сцены зелёные. Изменённые C++ файлы проверены отдельной компиляцией без SCU. Серия
  0001–0064 накладывается.

### Проверка на ПК

1. Сборка (меняется `material.h` — сборка почти полная), `build_windows.bat tests` — Mariner 150/150.
2. `tests
un_e2e.ps1 -Only g` — 10 сцен ok, новая `displacement`.
3. На глаз: плоскость или кусок палубы → Mesh → Tessellate Mesh... (ребро 2–5 см), в материале Displacement с картой
   высот (заклёпки, швы досок, вмятины), `scale` 0.01–0.05 м. Обойти камерой у самой поверхности: силуэт неровный,
   тень от рельефа; отъехать — LOD огрубляют, рельеф держится. Сфера из 8 сегментов с Phong — круглая.

## Плоские отражения (патч G6, `0063`)

* Зеркала, стёкла рубки, мокрая палуба, тихая вода в гавани — без трассировки лучей (X-Ray DG §3.23). Камера,
  отражённая в плоскости, каждый кадр снимает сцену, а поверхности этой плоскости читают снимок в экранных
  координатах.
* **`PlanarReflection3D`** (Node3D). Зеркало — плоскость XZ узла (нормаль +Y).
  * Камера идёт за текущей камерой вьюпорта: поле зрения, near / far, маска слоёв. Ось X у неё развёрнута, чтобы базис
    остался правым; изображение при этом зеркально по X.
  * Снимает во внутренний HDR-вьюпорт (`resolution_scale`, по умолчанию 0.5). Отсекает всё за зеркалом
    (`clip_offset`). Даёт «сырой» выход: без тонмаппинга, экспозиции, глоу и эффектов камеры, иначе они применились бы
    дважды.
  * Если камера за зеркалом или узел скрыт, ничего не рисует (`is_reflection_active()`).
  * Дочерние `GeometryInstance3D` узла — это поверхности зеркала. Узел сам записывает текстуру в их `BaseMaterial3D`
    и ставит им слой `surface_layer` (по умолчанию 20), который отражающая камера не видит, чтобы зеркало не отражало
    само себя. Ещё есть `cull_mask` и `max_distance`.
* **`BaseMaterial3D.planar_reflection_enabled`**, `_amount`, `_distortion`. Снимок читается в точке (1 − u, v), с
  наклоном по карте нормалей (рябь, вмятины) и размытием по шероховатости (8 выборок по диску). Материал должен быть
  своим у каждой плоскости.
* **`REFLECTION`** — новый выход фрагментного шейдера (vec4: цвет и вес). Он заменяет косвенный зеркальный свет после
  проб, неба, SSR и RT-отражений, во всех трёх рендерах. В Compatibility, как и радиантность, декодируется из sRGB.
* **`RS.camera_set_clip_plane(camera, enable, plane)`** — плоскость отсечения в мировых координатах. Работает через
  аппаратные clip distances (`gl_ClipDistance`), а не через косую проекцию: near / far проекции, кластеры света и
  экранные эффекты остаются как были.
  * Новый признак `RD::SUPPORTS_CLIP_DISTANCE`: Vulkan, если устройство умеет (на некоторых Mali нет), D3D12, Metal.
  * Compatibility — только на настольном OpenGL; GLES 3 (телефоны, веб) без отсечения.
* **`RS.camera_set_raw_output(camera, enable)`** — свет сцены как есть: линейно, экспозиция 1, без автоэкспозиции,
  глоу, коррекции, грейдинга и эффектов камеры.
* Цена: каждое видимое зеркало — ещё один проход сцены при `resolution_scale`. Зеркал должно быть немного, небольших и
  близких; лишнее режется через `cull_mask` и `max_distance`.

### Проверка

* doctest `[Mariner][G6]` ×3: `REFLECTION` (только во фрагменте); код материала компилируется, в unshaded отражения
  нет; значения `PlanarReflection3D` и их пределы; `mirror_transform` (положение за плоскостью, правый базис,
  отражённое направление, в том числе для наклонной плоскости); функции RS. Mariner 145/145.
* `mariner/tests/g/planar_reflection.gd` (новая, все три рендера). Металлический пол-зеркало, над ним красный куб, под
  полом синий куб прямо на пути отражающей камеры; AgX, экспозиция 1.4, глоу.
  * Отражение куба точно его цвета, то есть тонмаппинг применён один раз: Forward+ 0.831 / 0.247 / 0.149 у обоих;
    Mobile 0.847 / 0.235 / 0.137 у обоих; Compatibility 0.831 / 0.239 / 0.137 против 0.831 / 0.231 / 0.125.
  * В отражении красный, а не синий: плоскость отсечения работает.
  * При `amount` 0 куба в полу нет.
  * Шероховатость 0.6 размывает: рядом с краем отражения красный 0.012 → 0.395.
  * Камера под полом — отражение не рисуется.
* Регрессия на lavapipe, 29 сцен зелёные. Изменённые C++ файлы проверены и отдельной компиляцией без SCU. Серия
  0001–0063 накладывается.

### Обвязка тестов на ПК (изменена 11.11)

* `run_e2e.ps1`:
  * `SCRIPT ERROR` в логе теперь проваливает сцену, даже если строка `_check ok` напечатана. В прошлом прогоне
    `box_impostor` упал на `hull`, но показал ok.
  * В сводке появилось предупреждение, если движок собран раньше последнего патча в `mariner\patches`. Прошлый прогон
    0062 шёл на сборке 0061.

### Проверка на ПК

1. Сборка (G5c и G6 вместе: меняются заголовки RS, сборка полная), `build_windows.bat tests` — Mariner 145/145.
2. `tests\run_e2e.ps1 -Only g` — 9 сцен ok; в `box_impostor` есть строки «L-shape» (G5c), новая `planar_reflection`.
3. На глаз: `PlanarReflection3D` под стеклом рубки или лужей на палубе, `planar_reflection_enabled` в её материале,
   металл 1 / шероховатость 0–0.3. Обойти камерой; опустить камеру ниже зеркала — отражение пропадает.

## Box-импостеры по визуальной оболочке (патч G5c, `0062`)

* В G5b каждая грань вела луч по своей карте высот. Поэтому стену, которую грань видит ребром или которая скрыта за
  другой, эта грань показывала «колоннами» своей карты: внутренний угол Г-образного здания, ниша у выступа, хвост у
  тонкой мачты.
* Теперь луч идёт через коробку в пространстве объекта и проверяет рельефы всех граней сразу. Точка твёрдая, если она
  за поверхностью, которую видит каждая запечённая грань (визуальная оболочка пяти видов). Цвет, нормаль и глубина
  берутся с грани, которая видит точку на своей поверхности и обращена к лучу.
* `BaseMaterial3D.heightmap_impostor_faces` — массив `PackedVector4Array` из 26 векторов. Его записывает
  `BoxImpostorBaker` при `hull = true` (по умолчанию). На каждую грань:
  * U и V атласа и глубина рельефа как линейные функции от позиции в пространстве объекта;
  * касательная грани и знак битангенса.

  В конце массива — минимум и максимум коробки.
* С этим массивом и `heightmap_impostor` шейдер работает так:
  * луч от камеры в пространстве объекта; у ортографической камеры (карты теней солнца) — вдоль её оси;
  * шаги по длине луча в коробке (`heightmap_max_layers`), затем двоичный поиск; около 5 чтений рельефа на шаг;
  * карта нормалей грани, которая видит точку, раскодируется в её касательном базисе; `NORMAL` пишется напрямую;
    `DEPTH` и `LIGHT_VERTEX` берутся из точки попадания.
* Если массив короче, работает режим граней G5b (дешевле, но ошибается во внутренних углах).
* Осталось ограничение: полость, в которую не заглядывает ни одна грань (двор, закрытый с четырёх сторон, ниша под
  крышей), заливается.
* Импостеры, запечённые в G5b, остаются в режиме граней. Для оболочки их нужно перезапечь.

### Проверка

* doctest `[Mariner][G5c]`: код оболочки (uniform-массив, `impostor_solid`, луч от камеры, `NORMAL`, `DEPTH`)
  компилируется, в том числе без карты нормалей, с окнами и мокростью; короткий массив переключает в режим граней.
  Mariner 142/142.
* `mariner/tests/g/box_impostor.gd` (Forward+), здание с выступом и шестом:

  | | Оболочка (G5c) | Грани (G5b) |
  |---|---|---|
  | IoU силуэтов | 0.993 / 0.991 / 0.984 | 0.966 / 0.981 / 0.948 |
  | Разница цвета | 0.005 / 0.007 / 0.000 | 0.018 / 0.026 / 0.001 |
  | Тень на земле | 1.11 % (как у модели) | 1.06 % |

  * Г-образное здание, вид во внутренний угол: разница цвета 0.006 у оболочки против 0.044 у граней.
  * Mobile: силуэты (IoU 0.99).
* Регрессия на lavapipe, 26 сцен зелёные. Изменённые файлы проверены и отдельной компиляцией без SCU. Серия
  0001–0062 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 142/142.
2. `tests\run_e2e.ps1 -Only g` — 8 сцен ok; в логе `box_impostor` появились строки «L-shape».
3. На глаз: перезапечь здание из порта (Project > Tools > Bake Box Impostor) и обойти его камерой, особенно
   внутренние углы.

## Box-импостеры (патч G5b, `0061`)

* Дальняя модель (здание, склад, причал, судно на рейде) рисуется своей ограничивающей коробкой, это 10–12
  треугольников. На каждой грани лежит то, что ортографическая камера увидела с этой стороны: цвет, нормали и глубина
  рельефа под гранью. Параллакс ведёт луч взгляда в этот рельеф. В итоге верные параллакс и силуэт под любым углом,
  глубина для пересечений и карты теней солнца, а свет, мокрость (G4), окна (G5a) и туман — как у обычного материала.
  Идея опубликованных box/relief-импостеров, реализация своя.
* **Запекание** — `BoxImpostorBaker` (RefCounted): `bake(source) -> ArrayMesh` с материалом.
  * Снимается копия источника без скриптов в собственном вьюпорте: 5 сторон, 6 с `bake_bottom`. Снимки синхронные
    (`RS.force_draw`), поэтому вызывать из главного потока.
  * Проходы: цвет без освещения, нормаль и глубина, маска окон (поверхности с прозрачными материалами пишутся в
    `interior_mask_texture`, интерьеры G5a можно включить).
  * Квадратный атлас с одной плотностью (`texels_per_meter`, по умолчанию 8; `max_size` 2048; `padding` 4), поэтому
    один масштаб рельефа подходит всем граням. Прямоугольник грани в атласе записан в `CUSTOM0`. Цвета продлены в
    поля между гранями. Мипы сохраняют силуэт: альфа с сохранением покрытия, рельеф по максимуму.
  * Запекать в Forward+. В Mobile материалы, отличные от `BaseMaterial3D`, запекаются освещёнными; в Compatibility
    цвета LDR. Рисуется импостер всеми тремя рендерами.
* **Редактор**: выделить корень модели, затем **Project > Tools > Bake Box Impostor**. Меш сохраняется рядом со
  сценой (`<имя>_impostor.res`) и добавляется соседним `MeshInstance3D` в той же позиции (с отменой). Переключение
  модель / импостер — через visibility range у `GeometryInstance3D`, например модель до 300 м, импостер от 300 м с
  плавным переходом.
* **`BaseMaterial3D.heightmap_impostor`** (вместе с deep parallax):
  * честный луч (без ограничения сдвига); в ортографической проекции (карты теней солнца) — вдоль оси камеры;
    смещение глубины вдоль луча;
  * рельеф читается по текселям (nearest), пересечение уточняется двоичным поиском из 6 шагов, поэтому нет «лесенки»
    слоёв на крутом рельефе под скользящим углом;
  * силуэт задаёт рельеф: луч, ушедший за прямоугольник своей грани или дошедший до дна, ничего не рисует. Отброс
    делается в конце `fragment()`, после всех производных;
  * текстуры читаются с градиентами UV грани: сдвинутые UV на силуэтах прыгают по атласу, и GPU взял бы мелкие мипы.
* Ограничение метода: у каждой грани своя карта высот. Поверхность, которую грань видит ребром или которая скрыта
  за другой (внутренние стены Г-образного здания, ниша у выступа), показывают только грани, которые её видят. С
  некоторых углов грань показывает «колонну» своей карты высот: у ниши виден выступ вместо стены, у тонкой мачты вне
  граней появляется хвост. Чем ближе модель к своей коробке, тем лучше.

### Проверка

* doctest `[Mariner][G5b]` ×2: код материала в режиме импостера (честный луч, `PROJECTION_MATRIX`, отброс в
  конце, `textureGrad`, двоичный поиск) компилируется, в том числе с окнами G5a и картой нормалей; значения и пределы
  `BoxImpostorBaker`; упаковка атласа без перекрытий. Mariner 141/141.
* `mariner/tests/g/box_impostor.gd` (новая). Блок 10×8×6 м, выступ 4×3×1 м, шест на крыше, стекло сбоку; запекание
  24 текселя/м (атлас 612 px), модель и импостер с трёх ракурсов на 30 м:

  | Ракурс | IoU силуэтов | Силуэт модели дальше 1 px от импостера | Разница цвета |
  |---|---|---|---|
  | спереди 30° | 0.966 | 0.2 % | 0.018 |
  | сверху 45° | 0.981 | 0 | 0.026 |
  | слева | 0.948 | 0 | 0.001 |

  * лишнее у импостера дальше 1 px — 1.6 % и 2.9 %: «хвост» шеста;
  * тень солнца на земле: модель 1.11 %, импостер 1.06 % земли;
  * Forward+ полностью. На Mobile только силуэты: на llvmpipe направленный свет в Mobile пропадает случайно от
    запуска к запуску, и стоковый 4.7.2 ведёт себя так же (проверено официальной сборкой).
* Регрессия на lavapipe: 26 сцен зелёные, ошибок компиляции шейдеров 0. Серия 0001–0061 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 141/141.
2. `tests\run_e2e.ps1 -Only g` — 8 сцен ok (новая `box_impostor`). На RTX Mobile с солнцем должен совпасть по цвету:
   полезно прогнать `box_impostor.gd` с `--rendering-method mobile` и посмотреть «mean color difference», должно
   быть меньше 0.04.
3. На глаз: здание из порта, Project > Tools > Bake Box Impostor, затем сравнить модель и импостер с 100–500 м
   и обойти камерой. Тень солнца от импостера, импостер под дождём (G4).

## Фальшивые интерьеры за окнами (патч G5a, `0060`)

* `BaseMaterial3D.interior_enabled`: за каждым окном сетки по UV стоит комната-коробка, видимая в правильной перспективе
  под любым углом, без геометрии внутри. Порт, город и берег вдали получают «жилые» окна (X-Ray DG §3.14). Метод —
  опубликованный interior mapping (van Dongen 2008) с одной картинкой на комнату, как в поздних играх; реализация своя:
  луч взгляда пересекается со стенами, полом, потолком и задней стеной коробки, точка попадания ищется в картинке
  комнаты.
* Параметры:
  * `interior_rooms` — сетка окон на диапазон UV 0..1; `interior_room_size` — комната в метрах (ширина вдоль U,
    высота вдоль V, глубина);
  * `interior_texture` — атлас комнат (`interior_atlas_size` колонок × строк). Каждая картинка — вид комнаты из окна
    в перспективе: задняя стена в середине (`interior_back_wall` кадра, по умолчанию 0.5), боковые стены слева и
    справа, потолок сверху, пол снизу. Комната на окно случайная (и своя у каждого экземпляра), каждое второе окно
    зеркально; мип-уровень по сетке окон — без швов между комнатами;
  * `interior_mask_texture` — где стекло (красный канал, 1 — стекло); без текстуры стекло вся поверхность. Стекло
    тёмное и гладкое, отражает мир; комната видна сквозь него как эмиссия, при скользящем взгляде слабее (Френель);
  * `interior_brightness` — дневной свет в комнатах; `interior_lights`, `interior_lit_fraction`,
    `interior_light_color` — лампы: доля горящих окон, их яркость и цвет. Днём `lights = 0`, вечером поднимать.
* Нужны касательные меша (как для карты нормалей); с трипланарным наложением не работает.
* Forward+, Mobile и Compatibility (только код шейдера). В Compatibility эмиссия любого материала не линейна (LDR),
  поэтому лампы там ярче, но не ровно во столько раз.
* Это основа для G5b: box-импостеры зданий будут рисовать окна этим же кодом.

### Проверка

* doctest `[Mariner][G5a]`: значения по умолчанию и пределы; код материала (с эмиссией, мокростью и картой высот
  одновременно, unshaded, трипланар без интерьера) компилируется. Mariner 139/139.
* `mariner/tests/g/interior.gd` (новая; Forward+, Mobile, Compatibility). Фасад без света, на чёрном фоне видна только
  комната:
  * в лоб середина окна — задняя стена: 0.578 (ожидается 0.580 = цвет × 0.96 пропускания стекла), верх окна — потолок;
  * с 20° справа левая часть окна — левая стена, правая — задняя;
  * лампы 0.4 при яркости 0.2: все окна горят — ×2.96 (ожидается 3), ни одно — ×1.00;
  * за стеной маски комнаты нет;
  * атлас из двух комнат на 8 окнах: используются обе.
* Регрессия на lavapipe, 24 сцены зелёные, ошибок компиляции шейдеров 0. Серия 0001–0060 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 139/139.
2. `tests\run_e2e.ps1 -Only g` — 7 сцен ok (новая `interior`).
3. На глаз: здание или фасад с UV на всю стену, `interior_enabled`, `interior_rooms` = число окон по горизонтали и
   вертикали, `interior_room_size` = шаг окон в метрах и глубина 4–6 м, атлас 4×1 комнаты, маска окон.
   Обойти камерой — в окнах меняется перспектива. Ночью `interior_brightness` 0.05, `interior_lights` 3,
   `interior_lit_fraction` 0.4.

## Плёнка воды (патч G4c, `0089`)

* Повод — мокрый щебень в Terra: шероховатость ставилась прямо в 0.02–0.06, шершавая земля становилась зеркалом, и блик
  рассыпался по неровностям (ни одна струйка не читалась). Идея — из формулы света рендера DG X-Ray (мокрое у шершавого
  не зеркало: вода заполняет микрорельеф лишь частью); реализация своя, код не копировался.
* `WET_FILM` (fragment, float 0…1, пишется шейдером) — доля микрорельефа под водой. После фрагмента Forward+:
  * шероховатость = сухая → `min(сухая, clamp(сухая × 0.45, 0.06, 0.25))` по `WET_FILM`; лужа (сухая уже < 0.06) не
    шершавеет;
  * к горизонту гладкая поверхность воды берёт верх: к 0.04 по `(1 − N·V)³ × 0.8 × WET_FILM`.
* Мокрость декалей поверхности (GB2) идёт через ту же модель: `WET_FILM = max(WET_FILM, мокрость × 0.7)` (было
  `mix(шероховатость, 0.06, мокрость × 0.7)`; альбедо темнеет как раньше).
* Mobile и Compatibility: встроенное объявлено и игнорируется.
* doctest `[Mariner][G4c]`: встроенное есть, пишется, только во фрагменте.
* Не покрыто (нужен GPU): сами числа шероховатости; проверка на ПК — Terra, мокрый склон (`soil_slope`), струйки
  и мокрый щебень теперь не зеркало.

## Мокрые материалы (патч G4, `0059`)

* `Environment.wetness` (вызов RS — `environment_set_wetness`) — мокрость мира, от 0 (сухо) до 1 (насквозь). Её задаёт погода игры: дождь поднимает, высыхание со временем опускает. В шейдерах читается как встроенный `WETNESS`: добавлен вектор `weather` в данных сцены. В Compatibility значение 0.
* `BaseMaterial3D.wetness_enabled`, `wetness_amount`, `wetness_porosity`, `wetness_puddles`. Модель пористости и луж — по опубликованному методу (статьи Lagarde «Water drop»), реализация своя:
  * мокрость = `WETNESS` × amount × (1 − `OVERHEAD_COVER`), то есть под укрытием сухо (G1b);
  * пористая поверхность впитывает воду: альбедо темнеет до 0.45 от сухого;
  * плёнка воды: шероховатость стремится к 0.06; на крутых гранях (вода стекает) и на пористых (впитывают) — слабее;
  * с картой высот появляются лужи на ровном там, где карта ниже уровня воды, а уровень растёт с мокростью. В луже шероховатость 0.02, карта нормалей выпрямлена, металличность убрана, цвет немного темнее.
* Модель с данными мира из G1 даёт дождь на палубе по образцу CryEngine: мокро на открытом, сухо под навесом, капли ложатся на крыши (G1c).

### Проверка

* doctest `[Mariner][G4]` ×2:
  * `Environment.wetness` и встроенный `WETNESS`;
  * сгенерированный код материала: без карты высот, с картой высот и нормалей, с инверсией карты; компиляция кода; unshaded; пределы.
* Mariner 138/138.
* `mariner/tests/g/wetness.gd` (новая, Forward+ и Mobile), отношение мокрого к сухому при одном фоновом свете:
  * на открытом 0.724 (по формуле 0.725);
  * в луже 0.611 (по формуле 0.616);
  * под навесом 1.000; на Mobile карты сверху нет, поэтому там тоже мокро — 0.724;
  * блик солнца на мокрой плёнке ярче в 7 раз.
* Регрессия на lavapipe, 21 сцена зелёная, в том числе Mobile и Compatibility (`post.gd -- gt7`). Ошибок компиляции шейдеров 0.
* Серия 0001–0059 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 138/138.
2. `tests\run_e2e.ps1 -Only g` — 6 сцен ok.
3. На глаз: в Environment поставить `wetness = 1`, у материалов палубы включить `wetness_enabled`, у досок — пористость 0.6, у металла — 0. Включить `overhead_map_enabled` — под навесом должно быть сухо.

## Объёмы отсечения света (патч G3, `0058`)

* `Light3D.clip_volume_enabled`, `clip_volume_offset`, `clip_volume_size` (вызов RS — `light_set_clip_volume`). Это коробка в пространстве света; снаружи неё всенаправленный, прожекторный или площадной свет не светит. Лампа каюты или рубки без теней больше не освещает палубу, море и соседнее помещение сквозь борт и переборки. Идея взята у CryEngine (clip volumes), реализация своя.
* Как устроено:
  * В `LightData` (`light_data_inc.glsl`, теперь 272 байта) свободное поле `pad` стало флагом. За ним идут три строки коробки в пространстве вида: координата вдоль каждой оси света, внутри от −1 до 1. Базис света ортонормируется, поэтому масштаб узла коробку не растягивает.
  * Отсекаются освещение поверхностей (`light_process_omni` / `spot` / `area`, вершинный свет) и объёмный туман. Работает в Forward+ и Mobile.
  * Свет с коробкой остаётся растровым даже при `light_restir`: в ReSTIR DI летят лучи теней, там стены и так задерживают свет.
  * У выбранного источника в редакторе рисуется его коробка.
* Размер коробки: помещение плюс несколько сантиметров, но меньше толщины стен. Тогда внутренние грани стен оказываются внутри коробки, а наружные — снаружи.

### Проверка

* doctest `[Mariner][G3]` ×2: свойства, метод RS; строки коробки в пространстве вида (центр, грани, наружная точка, повёрнутый свет, масштабированный узел). Mariner 136/136.
* `mariner/tests/g/light_clip.gd` (новая, Forward+ и Mobile):
  * пол снаружи коробки всенаправленного света: 0.162 → 0.000;
  * снаружи коробки прожектора: 0.424 → 0.000;
  * внутри коробки без изменений (у прожектора −1.4 %: туда больше не доходит дальний всенаправленный свет);
  * освещённый туман вокруг всенаправленного света: 0.026 → 0.011.
* Регрессия на lavapipe, 17 сцен зелёные, ошибок компиляции шейдеров 0.
* Серия 0001–0058 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 136/136.
2. `tests\run_e2e.ps1 -Only g` — 5 сцен ok; `-Only e20` — ok (там ReSTIR и свет).

## Экспозиция по гистограмме (патч G2, `0057`)

* `CameraAttributes.auto_exposure_mode`: Average (сток) или Histogram. Вызов RS — `camera_attributes_set_auto_exposure_histogram`.
* В режиме Histogram сцена измеряется не средним по кадру, а гистограммой лог-яркости. Идея взята у CryEngine (AutoExposure) и X-Ray (net472), реализация своя.
  * Яркость каждого пикселя (наибольший канал, как в стоке) раскладывается по 64 корзинам. Корзины охватывают диапазон min/max и ещё по 2 ступени с каждой стороны.
  * Вес пикселя — гауссиана вокруг центра кадра, её сила задаётся `auto_exposure_center_weight` (по умолчанию 0.5).
  * Каждая корзина хранит ещё и среднее положение своих пикселей внутри себя. Иначе результат прилипает к центрам корзин: корзина шириной около трети ступени давала ошибку 8 %.
  * Итог — средняя лог-яркость между `auto_exposure_low_percentile` (0.5: тёмная половина не учитывается) и `auto_exposure_high_percentile` (0.98: самые яркие 2 % — солнце, лампы, окно — не учитываются).
  * Привыкание идёт в лог-пространстве. К свету — со скоростью `auto_exposure_speed`, к темноте — со своей `auto_exposure_speed_dark` (0.25).
  * Результат пишется в ту же текстуру 1×1, что читают тонмаппер и glow, поэтому они не менялись.
* Только compute. На Mobile автоэкспозиции в стоке нет вовсе («not supported when using subpasses»), там ничего не меняется.

### Проверка

* doctest `[Mariner][G2]` ×2: свойства и их пределы, метод RS, диапазон корзин. Mariner 134/134.
* `mariner/tests/g/auto_exposure.gd` (новая, lavapipe; неосвещённая сцена, серая стена во весь кадр):
  * без лампы оба режима дают стену 0.402;
  * лампа в 1.4 % кадра, в 300 раз ярче стены: среднее 0.402 → 0.076, гистограмма 0.402 → 0.402;
  * через 0.6 с после того, как сцена стала в 16 раз ярче, экспозиция пришла полностью (1.00); через 0.6 с после того, как стала в 16 раз темнее, — на четверть (0.26);
  * яркие углы вокруг серого центра: центр 0.084 при весе центра 0 и 0.352 при весе 1.
* Регрессия на lavapipe, 13 сцен зелёные, ошибок компиляции шейдеров 0 (в том числе `post.gd` на Mobile с `-- gt7`).
* Серия 0001–0057 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 134/134.
2. `tests\run_e2e.ps1 -Only g` — 4 сцены ok.
3. На глаз: мостик с окнами, выход на палубу, ночь с огнями. Сравнить `auto_exposure_mode` Average и Histogram.

## Укрытие и затенение неба в шейдерах, частицы на карте сверху (патчи G1b `0055`, G1c `0056`)

### G1b. `SKY_OCCLUSION` и `OVERHEAD_COVER`

* Новые встроенные `fragment()` в spatial-шейдерах, только для чтения. Оба считаются по карте сверху (G1a) в точке и по геометрической нормали до кода шейдера, и только если шейдер их использует.
  * `SKY_OCCLUSION` — доля открытого неба, такая же, как у автоматического затенения.
  * `OVERHEAD_COVER` — 1 под навесом, палубой или мостом, 0 на открытом. На краю укрытия значение плавно спадает (площадка в 2 текселя). Для дождя, снега и сухой земли под навесом.
* Без карты значения 1 и 0. На Mobile и Compatibility встроенные есть для совместимости и всегда дают 1 и 0.
* В VisualShader — входы `sky_occlusion` и `overhead_cover` (Input/Fragment).
* Проверка `mariner/tests/g/overhead_builtins.gd` (навес 6 × 6 м на 3 м):
  * под навесом укрытие 1.000, `SKY_OCCLUSION` 0.451; автоматическое затенение освещённого материала там же 0.450;
  * на открытой земле укрытие 0.000;
  * поперёк края крыши (z = 3) укрытие спадает от 1 к 0 на 0.4 м;
  * без карты 0 и 1.
* Тот же шейдер компилируется на Mobile и Compatibility.

### G1c. Столкновение частиц с картой сверху

* `GPUParticles3D.collision_overhead_map` (`RS.particles_set_overhead_map_collision`): частицы сталкиваются с картой сверху и вне кадра. Дождь и снег ложатся на крыши, палубу и землю вокруг камеры без узлов `GPUParticlesCollision3D`.
* Как работает:
  * берётся карта самого большого вида прошлого кадра, как экранная глубина в E22;
  * частицу, ушедшую под верх карты меньше чем на свой шаг плюс полосу, выталкивает вверх по нормали поверхности;
  * частица под навесом далеко ниже верха карты, поэтому её не трогает;
  * только частицы в мировых координатах.
* Проверка `mariner/tests/g/overhead_particles.gd` (узлов столкновения нет, экранное столкновение выключено):
  * дождь над крышей (верх 3.3 м) лежит на 3.29;
  * над открытой землёй — на −0.01;
  * дождь под крышей на неё не выталкивается и падает дальше;
  * без флага или с выключенной картой падает всё.
* По ходу работы нашлась и исправлена моя же ошибка: `textureSize` без сэмплера ломал компиляцию всех шейдеров частиц. Регрессия теперь ловит и «Error compiling». E22 `particles_depth.gd` зелёная.

### Проверка

* doctest `[Mariner][G1b]` ×2 (встроенные, входы VisualShader) и `[Mariner][G1c]` ×1. Mariner 132/132.
* Регрессия на lavapipe, 11 сцен зелёные, ошибок компиляции шейдеров 0: g (3), F `shading`, M `materials` (Forward+ и Mobile), E23 `post`, e20 `restir`, `sun_shadow`, `ddgi`, E22 `particles_depth`.
* Серия 0001–0056 накладывается.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 132/132.
2. `tests\run_e2e.ps1 -Only g` — 3 сцены ok; `-Only e22` — ok.

## Карта сверху и затенение неба (патч G1a, `0054`)

Первый пункт разбора 2 (`engine_gap_g.md`). Идея взята у CryEngine (HeightMapAO), реализация своя.

* `Environment.overhead_map_*` (`RS.environment_set_overhead_map`). Каждый кадр карта глубины сцены сверху рисуется вокруг камеры каждого вьюпорта.
  * Окно: квадрат `overhead_map_size` (по умолчанию 512 м), разрешение `overhead_map_resolution` (1024).
  * По высоте окно `overhead_map_height` (256 м), половина над камерой, половина под ней.
  * Окно сдвигается с камерой целыми текселями, поэтому затенение не «плывёт».
  * Что попадает в карту, задаёт маска слоёв `overhead_map_cull_mask`; частицы не рисуются.
* По карте затемняется фоновый свет неба или цвета и отражение неба: под навесом, палубой, мостом, между стенами, на улице, в долине.
  * Там, где работают SDFGI, VoxelGI, карты освещения или DDGI, затенение не применяется: они сами видят заслоны.
  * Пробы отражений заменяют отражение неба там, где действуют.
  * Только Forward+; на Mobile свойство ничего не делает.
* Как считается:
  * В текстуре RG16 с мипами хранятся средняя высота (какая доля площадки накрыта) и максимум. Максимум расширяется на тексель на каждом уровне, иначе тонкие стены теряют высоту.
  * Для каждой точки: 8 направлений, на каждом 8 колец от двух текселей до радиуса `overhead_map_sky_occlusion_radius` (16 м).
  * Карта — поле высот. Поэтому накрытая точка (навес) отличается от открытой (стена):
    * под навесом небо видно ниже угла края навеса;
    * у стены небо видно выше угла её верха.
  * Оба случая смешиваются по доле накрытия вокруг точки, так что у краёв навеса и у подножия стен нет швов.
* Ограничения карты как поля высот:
  * стекло и прозрачное в карту не попадают;
  * под широким навесом с открытыми боками свет идёт только сбоку, как и в жизни, но стена под навесом не отличается от открытого бока.

### Проверка

* doctest `[Mariner][G1a]` ×3: свойства и их пределы, метод RS; окно карты (целые тексели, малый сдвиг камеры не меняет окно); камера прохода и блок шейдера. Mariner 129/129.
* `mariner/tests/g/overhead_map.gd` (новая, lavapipe). В сцене только фоновый свет. Отношение яркости с картой к яркости без неё сравнивается с истинной видимостью неба, которую тест считает лучами по коробкам сцены:

  | Точка | Карта | Истинная |
  |---|---|---|
  | Под навесом 6 × 6 м на 3 м | 0.430 | 0.433 |
  | Под мостом 2 м шириной на 4 м | 0.701 | 0.755 |
  | У подножия стены 4 м | 0.511 | 0.570 |
  | Открытая земля | 0.946 | 0.969 |

  Сдвиг камеры на 0.1 м ничего не меняет (0.2598 → 0.2598).
* Регрессия на lavapipe, все 18 сцен зелёные: e20 (11), F (4), M, E23, E25b.
* Серия 0001–0054 накладывается. В `test_patches.sh` тег патча теперь `[EFGM]…`.

### Проверка на ПК

1. Сборка, `build_windows.bat tests` — Mariner 129/129.
2. `tests\run_e2e.ps1 -Only g` — «overhead_map_check ok».
3. На глаз в стенде terrain или в игре: `overhead_map_enabled = true` в Environment. Под мостами, навесами и палубой темнее без RT.

## Сборка на Windows (быстро, MSVC)

1. Git, Python 3, `pip install scons`, Visual Studio 2022 Build Tools («Разработка классических приложений на C++»).
2. `build_windows.bat` — проверяет инструменты (ставит SCons, если нет), собирает форк (папка над `mariner/`) в той ветке, что сейчас checkout (ничего не переключает и не накладывает), ставит зависимости D3D12,
   собирает редактор и шаблоны экспорта (`build_windows.bat editor` — только редактор). Около 20–40 мин на 8 ядрах. Полный лог — `mariner/build.log`.
3. Результат — `mariner/bin/godot.windows.editor.x86_64.exe` (+ DLL Streamline для DLSS). Им и открывать проект.
4. Тесты патчей: `build_windows.bat tests` — редактор с `tests=yes` (без шаблонов) и прогон `godot.windows.editor.x86_64.console.exe --test --headless --test-case="*Mariner*"`, итог в консоли, лог — `mariner/tests.log`. Переход между обычной сборкой и `tests` пересобирает движок целиком. Проверка серии патчей (Linux / Git Bash): `test_patches.sh [--repo <клон godot>] [--branch <ref>] [--binary <godot с tests=yes>]` — чистое наложение 0001–N на 4.7.2-stable, совпадение с коммитом форка (по умолчанию HEAD форка, в котором лежит `mariner/`, без `README.md`/`README.godot.md`/`mariner/`); в форке нет тегов апстрима — один раз `git -C .. fetch --no-tags https://github.com/godotengine/godot.git tag 4.7.2-stable`; `git diff --check`, clang-format изменённых строк, тесты. Подробно — `docs/test_plan.md`, раздел «Патчи движка».

Форк узнаётся в любой своей сборке, независимо от `BUILD_NAME`: тег `OS.has_feature("mariner")` есть всегда
(редактор, шаблоны), имя сборки по умолчанию — `mariner` (`Engine.get_version_info().build`; `BUILD_NAME` его
только переопределяет). Игра по нему (`EngineFeatures`) и
включает возможности патчей в шейдерах (`#define MARINER_ENGINE` в `shaders/engine_features.gdshaderinc`). На
стоковом Godot из Steam проект работает как раньше — патчи не обязательны.

## Сборка в облаке (кросс-компиляция MinGW)

Тот же форк собирается в Linux: `scons platform=windows use_mingw=yes target=editor d3d12=yes vulkan=yes
production=yes lto=none` (Streamline собирается и MinGW, `use_streamline=yes` по умолчанию; Mesa NIR для gcc — `godot-nir-static-x86_64-gcc-release.zip` в
`bin/build_deps/mesa-x86_64-gcc`). Медленнее и без Agility SDK — для проверки патчей.

`mariner/` в git форка: всё, кроме `bin/`, `deps/`, `venv/`, `tests/_runs/` и логов (`.gitignore` форка). В `test_patches.sh` при сравнении с серией папка исключена, как и README.

## Вывод звука в Windows без треска (патч AU2, `0116`)

`drivers/wasapi/audio_driver_wasapi.cpp`. Треск в стенде — провалы тишины по 7–8 и 17–18 мс на выходе (то, что
микширует Godot, было чистым): поток WASAPI не успевал дописать 10-мс буфер, пока главный поток (MMCSS «Games»,
TIME_CRITICAL) и рабочие потоки грузят все ядра.
- Поток вывода — задача MMCSS «Pro Audio», приоритет AVRT_PRIORITY_HIGH (без MMCSS — THREAD_PRIORITY_TIME_CRITICAL).
- `audio/driver/output_latency` действует: если он больше наибольшего периода IAudioClient3 (обычно 10 мс), вывод
  открывается через IAudioClient с буфером этой длины; раньше задержка молча урезалась до периода.
- В Terra `project.godot`: `audio/driver/output_latency=50`.

## Реверб с точным временем спада (патч AU3, `0117`)

`servers/audio/effects/reverb_filter.*`, `audio_effect_reverb.*`. У `AudioEffectReverb` время спада задаётся только
через `room_size` (обратная связь гребёнок 0,7…0,98 — RT60 примерно 0,6…10 с, точного значения нет). Новое:
- `decay_time` (с, RT60 на НЧ; 0 — как было): обратная связь каждой гребёнки g = 10^(−3·L/(fs·T)) по её длине L;
- `decay_hf_ratio` (0,05…1) на `decay_hf_reference` (Гц, по умолчанию 5000): ФНЧ в петле d решается точно из
  |H(f)| = 10^(−3L/(fs·T)·(1/ratio − 1)), |H|² = (1 − d)²/(1 − 2d·cos ω + d²) — квадратное уравнение.
- Тесты `tests/mariner/test_mariner_au3.cpp` (`[Mariner][AU3]`): коэффициенты и T20 отклика 0,3 / 1 / 2,5 с.
- В Terra — `TerraSoundEnv` (время по Эйрингу из probe среды слушателя), стенд `shots.bat soil_env`.
- Там же: зона Area3D только с ревербом (без подмены шины) больше не глушит прямой звук — раньше он шёл лишь в шину
  реверба (`audio_stream_player_3d.cpp`, ветка `if (area)`).
- И: звук стартует сразу во всех шинах, что выбрала панорама (своя / зоны и шина реверба зоны). Раньше в
  `start_playback_stream` уходила только своя шина, посыл в реверб появлялся тиком физики позже — короткий звук
  (щелчок, атака выстрела) в реверб не попадал вовсе (стенд soil_env 21.11: хвост 0).
- И: при `decay_time` обратная связь всепропускающих (0,7) снижается до спада за то же время — самый длинный
  (12,6 мс) сам звенел ~0,24 с, и короткий хвост (навес, 0,14 с) выходил 0,25 с (стенд 21.11).

## Свёртка с записанным откликом (патч AU4, `0118`)

`servers/audio/effects/audio_effect_convolution.*`, регистрация в `servers/register_server_types.cpp`. В Godot нет
свёрточного реверба. `AudioEffectConvolution`: равномерно разбитая свёртка overlap-save через БПФ (блок 256, БПФ 512,
своё радикс-2), мокрый сигнал запаздывает на блок (5,3 мс при 48 кГц). Отклик — `set_impulse(left, right, rate)`
(отсчёты float, правый может быть пуст), приводится к частоте микшера линейно, до 12 с; спектры готовятся в
вызывающем потоке, экземпляр подхватывает их по номеру версии. `wet`, `dry`.
- Тесты `tests/mariner/test_mariner_au4.cpp` (`[Mariner][AU4]`): БПФ туда-обратно; свёртка против прямой суммы
  (отклик 1000 отсчётов, куски по 300 кадров) — ошибка < 1e-3 от размаха.
- В Terra — хвост леса по записанным откликам OpenAIR (Коли, CC BY 4.0).
- И: `audio_server.cpp` — неиспользованный буфер шины чистится и у неактивного канала. Эффект с `process_silence`
  (свёртка, запись) получал на вход свой прошлый выход — хвост леса шёл по кругу и рос на 70 дБ (стенд 21.11).
- Тесты 21.11 (`build_windows.bat tests`): 201 из 201, в т. ч. AU3 и AU4. Тесты AU1 / AU1b больше не создают
  AudioStreamPlayer3D (без сцены и звукового сервера падали с SIGSEGV) — проверяют API через ClassDB.
