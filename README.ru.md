# Godot Engine — форк Mariner

[English](README.md) | **Русский** | [Українська](README.ua.md)

Форк [Godot Engine](https://github.com/godotengine/godot) для *Mariner Simulator* и наших будущих проектов.
Он основан на **Godot 4.8-stable** (переход с 4.7.2 — 17.12.2026) и добавляет расширения рендеринга и `RenderingDevice`:
- апскейлинг и генерация кадров: DLSS, DLSS-G и Reflex, AMD FSR 3.1 и генерация кадров FSR 3, динамическое разрешение;
- трассировка лучей на Vulkan и D3D12 (DXR 1.1): трассировщик путей, пробы DDGI с экранными пробами и трассированными отражениями,
  ReSTIR для множества источников света, тени солнца с трассировкой лучей;
- виртуализированная геометрия: кластерные LOD (DAG кластеров, выбираемый на GPU, для вида и для каждого прохода теней, со стримингом
  страницами), программный растеризатор на compute для крошечных экземпляров (камней) с буфером видимости, в том числе в тенях;
- тени: прокручиваемый кэш теней, пообъектная карта теней, контактные тени, цветные полупрозрачные тени;
- статическая геометрия под управлением GPU: отсечение, окклюзия и LOD на GPU;
- погода мира в материалах: карта сверху с перекрытием неба и укрытиями, влажность, водяная плёнка, снег;
- детализация без геометрии: фальшивые интерьеры за окнами, коробочные и октаэдрические импосторы, тесселяция с настоящим
  смещением, планарные отражения, поверхностные декали поверх тонкого G-буфера;
- сглаживание альфа-вырезов (аналитическая кайма, маски на полях расстояний) и субпиксельных тросов;
- постобработка: GTAO, размытие в движении, блики объектива, глубина резкости методом сбора, автоэкспозиция по гистограмме, цветокоррекция;
- материалы: диффузное отражение с многократным рассеянием, микрозатенение, sheen, тонкоплёночная иридесценция, физическая рефракция, пресеты F0 металлов;
- `RenderingDevice`: асинхронные вычисления, mesh-шейдеры (Vulkan и D3D12), вычисления на втором GPU;
- стриминг мипов текстур;
- 3D-звук: поглощение в воздухе, задержка распространения, фильтры на каждый голос, точное затухание реверберации, свёрточная реверберация;
- исправления багов стокового движка.

## Наши проекты

- [Game Model Viewer](https://chromewebstore.google.com/detail/game-model-viewer/fekpkhcdiimdfjhiamaadhpmfiikknof) — просмотр игровых ресурсов в Chrome.
- [Форк Godot](https://github.com/shibisty/godot) — этот репозиторий.

## Поддержка

Если эти проекты вам помогают, подумайте о том, чтобы поддержать их разработку на Patreon ❤️

[![Patreon](https://c5.patreon.com/external/logo/become_a_patron_button.png)](https://www.patreon.com/cw/shibisty)

Оригинальный README Godot находится в [`README.godot.md`](README.godot.md). Лицензия та же, MIT
([`LICENSE.txt`](LICENSE.txt)). Сторонние SDK сохраняют собственные лицензии (см. «Сторонний код»).

**Совместимость.** Проект, написанный для стокового Godot 4.8, открывается и работает в этом форке без изменений. Новые возможности
действуют только там, где они включены: режимы рендера шейдеров, настройки проекта, свойства узлов, вьюпорта и окружения, новые
методы. Новые значения перечислений добавлены в конец. Большинство возможностей — только Forward+; Mobile и Compatibility сохраняют
стоковое поведение, за исключением перечисленного ниже.

Исключения, где стоковый проект выглядит или ведёт себя иначе:
- **M1 и M2 включены по умолчанию** (`rendering/shading/overrides/multiscatter_diffuse`, `micro_shadowing`):
  материалы с диффузной моделью Burley по умолчанию и материалы с картой AO освещаются немного иначе, в Forward+
  и Mobile. Для стокового затенения выключите эти две настройки. Multi-bounce AO (наш M3 на 4.7) — своё у Godot 4.8.
- **Исправления стоковых багов** (E9, E14a, E16, E25c, `0038`, `0048`, `0051`, `0097`) меняют поведение там, где стоковый Godot был неправ: утечки, чтение
  за концом буферов, потерянные наборы uniform, пропущенные проходы глубины.
- **Исправления звука (AU2–AU4)**: `audio/driver/output_latency` учитывается в WASAPI, новый 3D-голос сразу попадает на шину
  реверберации области, а сухой звук остаётся на своей шине, когда область только добавляет реверберацию.

### Как определить форк

Каждая сборка этого форка содержит расширения, поэтому его можно распознать без каких-либо специальных флагов сборки:

* тег возможности **`mariner`** присутствует всегда: в редакторе, в шаблонах экспорта и с любым `BUILD_NAME`;
* имя сборки по умолчанию — `mariner` (`Engine.get_version_info().build`). Переменная `BUILD_NAME` переопределяет его, поэтому
  не полагайтесь на одно только имя сборки.

```gdscript
var mariner := OS.has_feature("mariner")
# Для конкретной возможности проверяйте API напрямую. В стоковом Godot этого метода нет:
var has_mesh := ClassDB.class_has_method("RenderingDevice", "draw_list_draw_mesh_tasks")
```

Тег возможности работает и в переопределениях настроек проекта, например `rendering/foo.mariner = true`.

Проверяйте наличие новых методов через `ClassDB` / `Engine.has_singleton` и вызывайте их через `call()`. Тогда тот же игровой код
будет работать и на стоковом Godot.

---

## Чем отличается от ванильной 4.8

| # | что | основной API | драйверы |
|---|---|---|---|
| **E1** | Встроенная переменная вершинного шейдера `PREVIOUS_FRAME` и `render_mode motion_vectors_transparent`: корректные векторы движения для поверхностей с вершинной анимацией и прозрачных. С ними TAA, FSR2 и DLSS не размазывают воду и пену | язык шейдеров | Forward+ (на Mobile/Compatibility `PREVIOUS_FRAME` всегда `false`) |
| **E2** | **NVIDIA DLSS Super Resolution / DLAA** через NVIDIA Streamline 2.10.0. Портировано из [NVIDIA-RTX/godot](https://github.com/NVIDIA-RTX/godot) (ветка `nvidia-pt-dlss`) | `Viewport.SCALING_3D_MODE_DLSS` (= 6), синглтон `Streamline`, `rendering/streamline/*` | Forward+, D3D12 и Vulkan, Windows |
| **E2b** | **NVIDIA Nsight Aftermath** (дампы падений GPU) и маркеры проходов для PIX / Nsight / RenderDoc | командная строка `--debug-shaders`, `--gpu-markers`; SCons `use_aftermath` | D3D12, Vulkan |
| **E3** | **DLSS Frame Generation** (включая Multi Frame Generation 3x/4x), **Reflex**, **PCL**. Наше дополнение: цвет без HUD, чтобы интерфейс не интерполировался | `Viewport.frame_generation`, `RenderingServer.viewport_set_frame_generation`, `rendering/streamline/reflex_mode`, `reflex_frame_limit_us`, `frame_generation_frames` | только игра (не редактор), D3D12 и Vulkan, Windows |
| **E4** | **Поздний непрозрачный проход**, `render_mode opaque_late`. Материал читает экран и глубину и при этом остаётся непрозрачным: пишет глубину, нормали и векторы движения. Нужен для воды с видимым объёмом | язык шейдеров; `RenderSceneBuffersRD.get_opaque_late_color/depth` | Forward+ |
| **E5a** | **Сцена трассировки лучей**: на Vulkan включены ray query и descriptor indexing, BLAS refit, массивы текстур переменной длины (bindless). Для каждого вьюпорта строится TLAS из мешей, MultiMesh и скиннутых мешей, с данными геометрии и материалов, для пользовательских `CompositorEffect` | `rendering/raytracing/scene_acceleration_structures`, `Viewport.raytracing_scene_*`, `RenderSceneBuffersRD.get_raytracing_*`, `RD.blas_update` | Vulkan; D3D12 (E5d) |
| **E5c** | **Трассировщик путей** (фоторежим). Логика трассировщика путей NVIDIA (BRDF, NEE, туман) перенесена в один вычислительный шейдер с inline ray query по TLAS из E5a. Наши дополнения: накопление между кадрами, лимит семплов, отсечение «светлячков», растровое небо, вода как диэлектрик (`rt_ior`, карты уклонов `rt_wave_*`, пена `rt_foam_*`), растровый объёмный туман<br><img src="docs/shots/0009.png" height="96"> | `Environment.pathtracing_*`, `RenderingServer.environment_set_pathtracing[_accumulation]`, `Viewport.get_pathtracing_sample_count()`, `reset_pathtracing()` | Vulkan, D3D12 (E5d) |
| **E6** | **Асинхронные вычисления**: вторая GPU-очередь, только для compute. Синхронизируется timeline-семафорами (Vulkan 1.2) или fence (D3D12). Работа, которую нельзя безопасно отправить во вторую очередь, автоматически выполняется на основной | `RD.async_compute_begin/end`, `async_compute_is_supported/is_active/set_enabled/get_info`, `TEXTURE_USAGE_ASYNC_COMPUTE_BIT`, `BUFFER_CREATION_ASYNC_COMPUTE_BIT`, `rendering/rendering_device/async_compute` | D3D12, Vulkan |
| **E7** | **Mesh- и task-шейдеры** в `RenderingDevice` (`VK_EXT_mesh_shader`): секции `#[task]` / `#[mesh]`, конвейеры без вершинного входа | `SHADER_STAGE_TASK/MESH`, `RDShaderSource.source_task/source_mesh`, `draw_list_draw_mesh_tasks[_indirect[_count]]`, `SUPPORTS_MESH_SHADER[_INDIRECT_COUNT]`, `LIMIT_MAX_MESH_*` | Vulkan; D3D12 (E7b); Metal: заглушки |
| **E8** | **Вычисления на втором GPU** (обычно встроенный GPU рядом с дискретным): список физических устройств и локальный `RenderingDevice` на любом из них. Локальные устройства обходят Streamline, Aftermath и XR | `RenderingServer.get_physical_devices()`, `RenderingServer.create_local_rendering_device_on(index)` | Vulkan, D3D12 |
| **E9** | Исправления: утечка буфера команд indirect MultiMesh (и его потеря при перевыделении); падение при выходе, когда callback асинхронного чтения RD — это лямбда GDScript | `RenderingDevice::buffer_is_valid()` (C++) | все |
| **E10** | **Кэш теней направленного света**: статическая геометрия каждого каскада рендерится один раз и переиспользуется, динамические объекты дорисовываются поверх каждый кадр<br><img src="docs/shots/0015.png" height="96"> | `GeometryInstance3D.shadow_cache_mode`, `rendering/lights_and_shadows/directional_shadow/cache*` | Forward+ |
| **E10b** | **Пообъектная карта теней** вдоль солнца, каждый кадр подгоняемая под объект (корабль)<br><img src="docs/shots/0016.png" height="96"> | `DirectionalLight3D.object_shadow_layers/_size/_from_cascade` | Forward+ |
| **E11** | *Убрано на 4.8*: в Godot 4.8 свои контактные тени в экранном пространстве | `Light3D.shadow_contact_shadows_allow`, `rendering/lights_and_shadows/contact_shadow/*` (4.8) | — |
| **E12** | **DDGI**: пробы освещённости с трассировкой лучей. Мировая сетка прокручивается вместе с камерой, плюс сетка в системе координат корабля. Пробы выносятся из стен. Небо и источники света хранятся в раздельных каналах с живыми множителями. Лучи проб попадают в бесконечную плоскость моря. Заместители только для трассировки лучей<br><img src="docs/shots/0018.png" height="96"> | `Environment.ddgi_*`, `DDGIVolume3D`, `GeometryInstance3D.raytracing_mode/raytracing_opacity`, `RS.environment_set_ddgi_sea` | Vulkan, D3D12 + ray query |
| **E13** | **Occlusion culling всех экземпляров** по глубине прошлых кадров (окклюдеры не нужны), с репроекцией на CPU<br><img src="docs/shots/0024.png" height="96"> | `Viewport.use_hiz_occlusion_culling`, `hiz_occlusion_reference`, `hiz_occlusion_reference_radius`, `rendering/occlusion_culling/use_hiz_occlusion_culling` | Forward+ |
| **E14** | Instance uniforms занимают только используемые слоты (в стоке: 16 на экземпляр, ≤ 4096 экземпляров). Экземпляры indirect MultiMesh отсекаются на GPU для каждого прохода теней<br><img src="docs/shots/0025.png" height="96"> <img src="docs/shots/0026.png" height="96"> | `RS.multimesh_set_indirect_shadow_culling` | RD-рендереры / Forward+ |
| **E15** | **Размытие в движении** по векторам движения; **блики объектива** (призраки, гало, солнечные лучи) и **грязь на объективе**<br><img src="docs/shots/0027.png" height="96"> <img src="docs/shots/0028.png" height="96"> | `CameraAttributes.motion_blur_*`, `lens_flare_*`, `lens_dirt_*` | Forward+ |
| **E16** | **Самозатенение parallax occlusion** и смещение глубины в BaseMaterial3D, основной источник света в `fragment()`. Стоковое исправление: шейдер, пишущий `DEPTH`, получает собственный проход глубины<br><img src="docs/shots/0029.png" height="96"> | `BaseMaterial3D.heightmap_self_shadow/_strength`, `heightmap_depth_offset`; `MAIN_LIGHT_DIRECTION`, `MAIN_LIGHT_SHADOW` | Forward+, Mobile |
| **E17** | *Убрано на 4.8*: в Godot 4.8 свой стриминг текстур | `rendering/textures/streaming/*` (4.8) | — |
| **E18** | **GTAO с bent normals** (портировано из Spartan Engine, MIT): небо и пробы семплируются вдоль искривлённой нормали, specular occlusion на основе конусов, multi-bounce<br><img src="docs/shots/0031.png" height="96"> | `Environment.ssao_gtao`, `ssao_bent_normals`, `RS.environment_set_ssao_gtao` | Forward+ |
| **E19** | **Динамическое разрешение**: удерживает время кадра GPU, меняя 3D-масштаб<br><img src="docs/shots/0032.png" height="96"> | `Viewport.dynamic_resolution_*`, `rendering/scaling_3d/dynamic_resolution/*` | все |
| **E20** | **ReSTIR DI**: множество источников света с тенями на трассировке лучей и денойзером. **E20b–d**: тени солнца и луны на трассировке лучей, включая воду из E4, при желании только за пределами карт теней. **E20e**: теневые лучи выполняют альфа-тест (карточки листвы, сети) и учитывают пропускание `raytracing_opacity`<br><img src="docs/shots/0037.png" height="96"> <img src="docs/shots/0041.png" height="96"> | `Light3D.light_restir`, `Environment.restir_*`, `DirectionalLight3D.restir_shadow_mode` | Vulkan, D3D12 + ray query |
| **E21** | **Цветные полупрозрачные тени** солнца (стекло, паруса)<br><img src="docs/shots/0033.png" height="96"> | `GeometryInstance3D.shadow_translucent`, `rendering/lights_and_shadows/directional_shadow/translucent_shadow_size` | Forward+ |
| **E22** | **Коллизии GPU-частиц в экранном пространстве**<br><img src="docs/shots/0034.png" height="96"> | `GPUParticles3D.collision_screen_space` | Forward+ |
| **E23** | **Тонмаппер Gran Turismo 7** (из Spartan Engine, MIT), зернистость плёнки, хроматическая аберрация, дисторсия объектива, повышение резкости AMD CAS<br><img src="docs/shots/0036.png" height="96"> | `Environment.TONE_MAPPER_GT7`, `CameraAttributes.image_*` | GT7: все три рендерера; остальное: Forward+ |
| **E24** | Апскейлер **AMD FSR 3.1** и **генерация кадров FSR 3** (FidelityFX SDK 1.1.4, MIT)<br><img src="docs/shots/0038.png" height="96"> <img src="docs/shots/0039.png" height="96"> | `Viewport.SCALING_3D_MODE_FSR3` (= 7), `Viewport.frame_generation` | апскейлер: Forward+; генерация кадров: Vulkan, D3D12 (E24c), с V-Sync |
| **E25** | **Статическая геометрия под управлением GPU**: подходящие меши группируются в батчи. Для каждого экземпляра на GPU: отсечение по пирамиде видимости, окклюзия по Hi-Z из E13 или по окклюдерам, LOD меша, диапазон видимости. Стоковое исправление: indirect MultiMesh с LOD читал за концом индексного буфера LOD<br><img src="docs/shots/0044.png" height="96"> | `GeometryInstance3D.gpu_static`, `RS.scenario_get_gpu_static_info()`, `RS.multimesh_set_indirect_view_culling` | Forward+ |
| **F1** | **GTAO с битовой маской видимости** (Therrien и др. 2023): предполагаемая толщина того, что на экране, чтобы тонкие объекты не отбрасывали тёмные ореолы<br><img src="docs/shots/0047.png" height="96"> | `Environment.ssao_gtao_thickness` | Forward+ |
| **F2** | **Глубина резкости методом сбора**: половинное разрешение, тайлы CoC с расширением ближней зоны, кольца по форме диафрагмы, фоновый слой без затекания на более резкие близкие объекты (без ореолов), передний слой размывается поверх того, что за ним, диски боке от ярких точек<br><img src="docs/shots/0051.png" height="96"> | `rendering/camera/depth_of_field/depth_of_field_mode` (по умолчанию Gather) | Forward+, один вид |
| **F3** | **Цветокоррекция** в линейном свете: баланс белого (Кельвины, оттенок), тени / средние тона / света, ASC CDL в ACEScct, насыщенность; сохраняющее оттенок отображение гаммы после тонмаппера | `Environment.color_grading_*`, `RS.environment_set_color_grading` | Forward+ |
| **F3b** | **Ночное зрение** (сдвиг Пуркинье) в цветокоррекции: ниже заданной яркости сцены цвета уходят в подкрашенную скотопическую яркость<br><img src="docs/shots/0049.png" height="96"> | `Environment.color_grading_night_vision*`, `RS.environment_set_color_grading_night_vision` | Forward+ |
| **F3c** | **Инструменты цветокоррекции**: микшер каналов, контраст вокруг среднего серого (ACEScct), vibrance, кривые по каналам (гамма теней, средняя точка, масштаб светов)<br><img src="docs/shots/0052.png" height="96"> | `Environment.color_grading_mixer_*`, `_contrast`, `_vibrance`, `_curves_*`; `RS.environment_set_color_grading_channel_mixer` / `_curves` | Forward+ |
| **G1a** | **Карта сверху и перекрытие неба**: глубина сцены сверху вокруг каждой камеры (шаги на целые тексели), и по ней затемняется окружающий свет от неба / цвета и отражение неба под крышами, палубами и мостами, между стенами, на улицах и в долинах (как height map AO в CryEngine). Нависания и стены различаются; не там, где действуют SDFGI, VoxelGI, лайтмапы или DDGI<br><img src="docs/shots/0054.png" height="96"> | `Environment.overhead_map_*`, `RS.environment_set_overhead_map` | Forward+ |
| **G1b** | **Перекрытие неба и укрытия в шейдерах**: встроенные переменные фрагментного шейдера `SKY_OCCLUSION` (видимость неба по карте сверху) и `OVERHEAD_COVER` (1 под крышей, палубой или мостом: ни дождя, ни снега), входы VisualShader; 1 / 0 без карты<br><img src="docs/shots/0055.png" height="96"> | язык шейдеров, VisualShader | Forward+ (Mobile, Compatibility: значения по умолчанию) |
| **G1c** | **Частицы сталкиваются с картой сверху** вне поля зрения: дождь и снег ложатся на крыши, палубы и землю без узлов коллизии; частицы под укрытием не переносятся на него | `GPUParticles3D.collision_overhead_map`, `RS.particles_set_overhead_map_collision` | Forward+ |
| **G2** | **Автоэкспозиция по гистограмме**: логарифм яркости в 64 корзинах, среднее между двумя процентилями (по умолчанию отбрасываются более тёмная половина и самые яркие 2 % — солнце, лампы, окна), взвешивание к центру, отдельная скорость адаптации к более тёмным сценам; та же яркость 1x1, которую читает тонмаппер<br><img src="docs/shots/0057.png" height="96"> | `CameraAttributes.auto_exposure_mode`, `_low_percentile`, `_high_percentile`, `_center_weight`, `_speed_dark`; `RS.camera_attributes_set_auto_exposure_histogram` | Forward+ (Mobile: среднее) |
| **G3** | **Объёмы отсечения света**: бокс в пространстве источника, вне которого omni-, spot- или area-свет не светит (лампа в каюте не освещает палубу сквозь корпус); освещение поверхностей и объёмный туман; бокс в редакторе; отсекаемые источники остаются растеризуемыми<br><img src="docs/shots/0058.png" height="96"> | `Light3D.clip_volume_enabled`, `_offset`, `_size`; `RS.light_set_clip_volume` | Forward+, Mobile |
| **G4** | **Мокрые материалы**: влажность мира (`WETNESS` в шейдерах), задаваемая погодой игры; пористые поверхности темнеют, водяная плёнка их сглаживает (на крутых гранях меньше), лужи на ровной земле ниже уровня карты высот; под укрытием сухо (`OVERHEAD_COVER`)<br><img src="docs/shots/0059.png" height="96"> | `Environment.wetness`, `BaseMaterial3D.wetness_*`, `RS.environment_set_wetness` | Forward+, Mobile (без укрытий) |
| **G5a** | **Фальшивые интерьеры за окнами** (interior mapping): комната-коробка за каждым окном UV-сетки, видимая с правильной перспективой, из атласа изображений комнат (случайная комната для каждого окна и экземпляра), поверх стекло, ночью окна светятся<br><img src="docs/shots/0060.png" height="96"> | `BaseMaterial3D.interior_*` | все |
| **G5b** | **Коробочные импосторы**: далёкая модель рисуется как её ограничивающий бокс — цвет, нормали и рельеф каждой грани в квадратном атласе, глубокий параллакс трассирует в него луч взгляда (настоящий луч, бинарный поиск, силуэт по рельефу, глубина для пересечений и карт теней); бейкер и инструмент редактора<br><img src="docs/shots/0061.png" height="96"> | `BoxImpostorBaker`, `BaseMaterial3D.heightmap_impostor`, Project > Tools > Bake Box Impostor | все (запекание: Forward+) |
| **G5c** | **Коробочные импосторы по visual hull**: луч взгляда трассируется сквозь бокс сразу по рельефам всех граней — внутренние углы и стены, видимые одной гранью с ребра, получаются правильно (Г-образные здания, ниши)<br><img src="docs/shots/0062.png" height="96"> | `BaseMaterial3D.heightmap_impostor_faces`, `BoxImpostorBaker.hull` | все |
| **G6** | **Планарные отражения**: камера, отражённая относительно плоскости, рендерит сцену (сырой HDR, обрезанный по плоскости аппаратными clip distances), поверхности плоскости читают результат в экранном пространстве — зеркала, стекло, мокрые палубы, спокойная вода без трассировки лучей<br><img src="docs/shots/0063.png" height="96"> | `PlanarReflection3D`, `BaseMaterial3D.planar_reflection_*`, `REFLECTION`, `RS.camera_set_clip_plane` / `camera_set_raw_output`, `RD::SUPPORTS_CLIP_DISTANCE` | все |
| **G7** | **Тесселяция и смещение**: меш тесселируется один раз до целевой длины ребра (без T-стыков, по желанию сглаживание Фонга), вершинный шейдер смещает его по карте высот с попиксельной нормалью рельефа, LOD, построенные по смещённой форме, огрубляют его с расстоянием — настоящее смещение без аппаратных шейдеров тесселяции<br><img src="docs/shots/0064.png" height="96"> | `BaseMaterial3D.displacement_*`, `MeshTessellator`, MeshInstance3D > Mesh > Tessellate Mesh... | все |
| **G4b** | **Снег**: снег мира лежит на том, что обращено вверх (с учётом деталей карты нормалей), вплоть до самого крутого склона, на котором он держится, сначала в низких местах карты высот, под укрытиями его нет; влажность и снег также в рендерере Compatibility<br><img src="docs/shots/0065.png" height="96"> | `Environment.snow`, `SNOW`, `BaseMaterial3D.snow_*`, `RS.environment_set_snow` | все |
| **G7b** | **Шейдерные возможности форка в VisualShader**: настоящее смещение и нормаль рельефа как узлы, выход планарного отражения, влажность и снег мира как входы<br><img src="docs/shots/0066.png" height="96"> | `VisualShaderNodeDisplace`, `VisualShaderNodeHeightNormal`, выход Reflection, входы wetness / snow | все |
| **G5d** | **Шторы и жалюзи** в окнах фальшивых интерьеров: задёрнуты или опущены на случайную величину для каждого окна, освещены из комнаты<br><img src="docs/shots/0067.png" height="96"> | `BaseMaterial3D.interior_curtains` / `_blinds` / `_curtain_color` | все |
| **G6b** | **PlanarReflection3D в редакторе**: гизмо с ручками размера, предпросмотр отражения камерой редактора (сцена не затрагивается); пока зеркало вне поля зрения, отражение не рендерится | `PlanarReflection3D.is_in_view` | все |
| **G7c** | **Мипмап карты смещения**, выбранный под тесселированный меш (примерно тексель на ребро), задаётся инструментом Tessellate Mesh...<br><img src="docs/shots/0069.png" height="96"> | `MeshTessellator.get_displacement_texture_lod` | все |
| **E13b** | **Пирамида глубины кадра** для эффектов и отсечения на GPU: каждый мипмап диапазона глубины (дальняя, ближняя), строится по запросу<br><img src="docs/shots/0070.png" height="96"> | `RenderSceneBuffersRD.get_hiz` | Forward+, Mobile |
| **E14c** | **Второй vec4 пользовательских данных** на экземпляр MultiMesh (`INSTANCE_CUSTOM2`)<br><img src="docs/shots/0071.png" height="96"> | `MultiMesh.use_custom_data2`, `RS.multimesh_instance_set_custom_data2` | Forward+, Mobile |
| **G5e** | **Октаэдрические импосторы с глубиной** для далёких кранов, мачт, кораблей: один квад, смешиваются 3 кадра с параллакс-трассировкой, освещаемые нормали, настоящая глубина и тени; запекание в редакторе<br><img src="docs/shots/0072.png" height="96"> | `OctahedralImpostorBaker` | Forward+, Mobile, Compatibility |
| **E10c** | **Прокручиваемые каскады теней**: каскад, сместившийся вместе с камерой, сдвигает свою кэшированную глубину и дорисовывает только открывшиеся полосы; изображение то же, что при полной перерисовке<br><img src="docs/shots/0073.png" height="96"> | `rendering/lights_and_shadows/directional_shadow/cache_scrolling` | Forward+ |
| **E5d** | **Трассировка лучей на D3D12** (DXR 1.1): трассировщик путей, DDGI, ReSTIR и тени с трассировкой лучей, как на Vulkan. Основано на upstream PR #118654 (новая Mesa); буферы мешей как массив storage-буферов вместо адресов, bindless-текстуры с waterfall по неоднородным индексам | `RenderSceneBuffersRD.get_raytracing_geometry_buffers` | D3D12 |
| **E7b** | **Mesh- и task-шейдеры на D3D12** (mesh shader tier 1, SM 6.5): SPIR-V → HLSL (SPIRV-Cross) → DXIL (DXC, `dxcompiler.dll` рядом с исполняемым файлом), `DispatchMesh` и `ExecuteIndirect` | как E7 | D3D12 |
| **E24c** | **Генерация кадров FSR 3 на D3D12**: второй present цепочки обмена в драйвере D3D12 | `Viewport.frame_generation` | D3D12 |
| **AA1** | **Аналитический край альфа-выреза**: полностью покрытая середина остаётся непрозрачной, край смешивается в прозрачном проходе, вдали покрытие берётся из мипмапа (далёкая трава не исчезает). Без MSAA и без истории; лучше всего вместе с FSR 3.1<br><img src="docs/shots/0083.png" height="96"> | `BaseMaterial3D.ALPHA_ANTIALIASING_FRINGE`, `render_mode alpha_fringe` | Forward+, Mobile (AA4) |
| **AA2** | **Альфа-маски на полях расстояний**: маски albedo / SDF / MSDF, запечённые из альфы (msdfgen); контур листа остаётся резким при увеличении. Трассировщик путей, DDGI и ReSTIR проверяют ту же маску<br><img src="docs/shots/0084.png" height="96"> | `BaseMaterial3D.alpha_mask_mode`, `alpha_mask_texture`, `bake_alpha_mask()` | все |
| **AA3** | **Сглаженные тросы** (wires Перссона): цилиндр вдоль локальной оси Y тоньше пикселя рисуется шириной в полпикселя, а недостающая толщина передаётся прозрачностью; такелаж и леера не распадаются на точки и не мерцают<br><img src="docs/shots/0085.png" height="96"> | `BaseMaterial3D.wire_antialiasing` (с `TRANSPARENCY_ALPHA`) | все |
| **AA4** | Кайма AA1 в рендерере Mobile; переход на альфу мипмапа на уровнях 0…2<br><img src="docs/shots/0086.png" height="96"> | как AA1 | Mobile |
| **GB1** | **Тонкий G-буфер**: по запросу depth prepass в Forward+ также пишет альбедо и класс поверхности<br><img src="docs/shots/0087.png" height="96"> | `CompositorEffect.needs_gbuffer`, `BaseMaterial3D.surface_class`, `SURFACE_CLASS` | Forward+ |
| **GB2–GB3** | **Поверхностные декали**: следы ног, колеи и воронки меняют высоту (нормаль), влажность, шероховатость и цвет любой поверхности под ними; перекрывающиеся высоты складываются, реакция зависит от класса поверхности<br><img src="docs/shots/0088.png" height="96"> | `render_mode surface_decal` | Forward+ |
| **G4c** | **Водяная плёнка**: материал записывает долю своего микрорельефа под водой; затем Forward+ сглаживает шероховатость как у воды на шероховатой поверхности (Френель к горизонту). Влажность декалей использует ту же модель<br><img src="docs/shots/0089.png" height="96"> | `WET_FILM` | Forward+ |
| **L1** | **Экранные пробы DDGI**: проба на каждые 16 (8) пикселей видимой поверхности, лучи через TLAS, попадания читают освещённый предыдущий кадр; контактный отражённый свет и перекрытие неба поверх сеток DDGI<br><img src="docs/shots/0090.png" height="96"> | `Environment.ddgi_screen_probes_enabled` | Vulkan, D3D12 + ray query |
| **L2** | **Отражения**: трассированные глянцевые отражения до заданной шероховатости (луч на 2×2 пикселя, накопление и фильтр вдоль поверхности), зеркальная составляющая шероховатых поверхностей из экранных проб вместо неба<br><img src="docs/shots/0091.png" height="96"> | `Environment.ddgi_reflections_max_roughness` | Vulkan, D3D12 + ray query |
| **V1** | **Кластерные LOD — DAG кластеров** (meshoptimizer): кластеры по 128 треугольников, группы упрощаются уровень за уровнем с зафиксированными границами; любой порог ошибки разрезает меш без дыр. Сохраняется вместе с мешем | `ArrayMesh.build_cluster_lod()` | — (CPU) |
| **V2** | **Кластерные LOD на GPU**: для `MeshInstance3D` с DAG вычислительный проход каждый кадр выбирает разрез по ошибке на экране (список камеры в пирамиде видимости), он рисуется как обычная поверхность через indirect draw<br><img src="docs/shots/0096.png" height="96"> | `mesh_lod_threshold` | Forward+ |
| **V3** | **Кластерные LOD в тенях**: у каждого прохода теней свой разрез (ошибка меньше текселя его карты; для каскадов в мировых единицах, поэтому кэш E10 остаётся действительным), отсекается его плоскостями, в том числе для мешей вне вида; один общий индексный буфер, записываемый на GPU<br><img src="docs/shots/0097.png" height="96"> | — | Forward+ |
| **V4** | **Стриминг кластерных LOD**: кластеры в общем GPU-пуле, страницы (группы DAG) загружаются по запросам отбора (асинхронная обратная связь, бюджет на кадр), корни всегда резидентны, вытеснение по возрасту; пока страница не пришла, рисуется более грубый предок, без щелей<br><img src="docs/shots/0098.png" height="96"> | `rendering/mesh_lod/cluster_streaming/pool_size_mb`, `RS.cluster_streaming_get_stats()` | Forward+ |
| **V5-T1** | **Программный растеризатор — буфер видимости**: крошечные треугольники MultiMesh (камни) растеризуются compute-шейдером (edge-функции, атомики глубины и полезной нагрузки) в буфер видимости вьюпорта; аппаратные проходы камеры их пропускают<br><img src="docs/shots/0093.png" height="96"> | `MultiMesh.software_raster` | Forward+ |
| **V5-T2** | **Затенение из буфера видимости**: программно растеризованные экземпляры затеняются обычным материалом Godot — экранный прямоугольник объекта в prepass и непрозрачном проходе, атрибуты пикселя из буфера, затем свет, тени, GI и туман, как для любой поверхности<br><img src="docs/shots/0094.png" height="96"> | `render_mode visibility_resolve` | Forward+ |
| **V5-T3** | **Разделение по размеру на экране**: indirect MultiMesh с `software_raster` и отсечением по виду на GPU (E25) отдаёт программному растеризатору только экземпляры до 32 пикселей (после пирамиды видимости и Hi-Z), остальные рисуются как меши с LOD<br><img src="docs/shots/0095.png" height="96"> | `RS.multimesh_set_indirect_view_culling` | Forward+ |
| **V5a** | **Программный растеризатор в тенях**: в каскадах солнца и пообъектной карте экземпляры до 32 текселей растеризуются compute-шейдером и их глубина вливается в карту теней; остальные — как меши<br><img src="docs/shots/0100.png" height="96"> | `RS.multimesh_set_indirect_shadow_culling` + `software_raster` | Forward+ (spot, omni: меши) |
| **M1–M2** | **Материалы** по докладу «Material Advances in Call of Duty: WWII» (Chan 2018): диффузное отражение с многократным рассеянием, микрозатенение прямого света по AO материала | `rendering/shading/overrides/multiscatter_diffuse`, `micro_shadowing` (включены по умолчанию) | Forward+, Mobile |
| **M6** | **Sheen** (ткань): лепесток Charlie (Estevez и Kulla 2017) с энергией, забираемой у базового слоя<br><img src="docs/shots/0048.png" height="96"> | `BaseMaterial3D.sheen_*`; встроенные переменные фрагментного шейдера `SHEEN`, `SHEEN_ROUGHNESS` | Forward+, Mobile |
| **F5** | **Тонкоплёночная иридесценция** (Belcour и Barla 2017): масло на воде, цвета побежалости | `BaseMaterial3D.iridescence_*`; `IRIDESCENCE`, `IRIDESCENCE_IOR`, `IRIDESCENCE_THICKNESS` | Forward+, Mobile |
| **F6** | **Физическая рефракция**: показатель преломления, толщина пластины, поглощение по Бугеру — Ламберту — Беру, Френель на границе раздела | `BaseMaterial3D.refraction_physical`, `refraction_ior`, `refraction_thickness`, `refraction_absorption_color/_distance` | Forward+, Mobile |
| **M4, M8** | Reoriented normal mapping для detail-нормали; измеренные F0 для 13 металлов | `BaseMaterial3D.detail_normal_rnm`, `BaseMaterial3D.get_metal_albedo(Metal)` | все |
| **M5** | Окклюзия по высоте и впадинам из карты нормалей, для материалов без карты AO | `Image.normal_map_to_height()`, `Image.normal_map_to_cavity()` | — (CPU) |
| **F4** | Ограничитель шероховатости (specular anti-aliasing) измеряет дисперсию нормалей в выходных пикселях при темпоральном апскейлере | `rendering/anti_aliasing/screen_space_roughness_limiter/*` | Forward+, Mobile |
| **DG-M** | **Рассеивающие заместители для DDGI** (крона дерева): часть света, которую луч пробы теряет в экземпляре, рассеивается дальше, окрашенная альбедо | `GeometryInstance3D.raytracing_scattering` | Vulkan, D3D12 + ray query |
| **L1b–L1e** | **Стабильность и точность экранных проб**: пробы в центрах тайлов (опционально с джиттером), затухание на далёкой земле, освещённость совпадает с сетками DDGI, опциональное переиспользование предыдущего кадра | `rendering/global_illumination/ddgi/screen_probes_jitter`, `screen_probes_reuse_frame` | Vulkan, D3D12 + ray query |
| **E19b** | **DLSS сохраняет свой контекст**, когда меняется только 3D-масштаб: без прогревочных кадров, история сохраняется | — | как E2 |
| **GB4** | **Material prepass**: `fragment()` выполняется один раз в depth prepass, цветовой проход только освещает пиксель | `render_mode material_prepass` | Forward+ |
| **E16b** | **Консервативная глубина** для шейдеров, которые только отодвигают `DEPTH` от камеры | `render_mode depth_farther` | Forward+ |
| **AU1** | **Звук на открытом воздухе**: поглощение в воздухе по ISO 9613-1, задержка распространения, свободный фильтр нижних частот на каждый голос | `AudioStreamPlayer3D.air_absorption`, `propagation_delay`, `lowpass_cutoff_hz`, `AudioServer.set_air_conditions` | все |
| **AU1b** | **Одна полоса параметрического эквалайзера на голос** (провал от земли и тому подобное) | `AudioStreamPlayer3D.peak_eq_hz/_db/_q` | все |
| **AU2** | **WASAPI без выпадений**: запрошенная задержка вывода применяется, аудиопоток работает как MMCSS «Pro Audio» | `audio/driver/output_latency` | Windows |
| **AU3** | **Реверберация**: точное время затухания и затухание высоких частот; исправлены посылы реверберации областей | `AudioEffectReverb.decay_time`, `decay_hf_ratio`, `decay_hf_reference` | все |
| **AU4** | **Свёрточная реверберация** с измеренной импульсной характеристикой (до 12 с) | `AudioEffectConvolution` | все |
| **исправления** | Маски стадий барьеров асинхронных вычислений E6 (`0013`); 3D-шейдеры Compatibility не компилировались (`0033`); материал, у которого `Texture2DRD` потеряла свою RD-текстуру, переставал рисоваться (`0038`); проходы глубины и unshaded в Mobile не компилировались при включённом `micro_shadowing` (`0046`); имена бэкендов FFX 3 копировались через `wcsncpy` без терминатора, выходы sheen и иридесценции в VisualShader и текстовом редакторе шейдеров (`0047`); взаимоблокировка при запуске между компиляцией вариантов шейдеров и конвейеров, стоковая (`0048`); мягкие тени направленного света (PCSS): ореол вокруг тонких объектов, отсутствие контактного затвердения, вдвое больший размер источника, самозатенение наклонных приёмников в ядре; неинициализированная раскладка `EditorDock`, всё стоковое (`0051`); тесты собираются на Windows (макросы `near` / `far`, `0072`); сборка D3D12 останавливается на Mesa NIR без трассировки лучей, исполняемый файл перелинковывается при изменении библиотек NIR (`0075`, `0077`); генерация кадров FSR 3 на D3D12 через несколько секунд приводила к удалению устройства (`0079`); версия кэша шейдеров 5 после E5d (`0080`); синглтон редактора не запрашивается при запусках из командной строки, стоковое (`0097`); D3D12: сообщения отладочного слоя в логе с `--gpu-validation` (`0100`), барьер, стадии которого не соответствуют его доступу, сохраняет доступ вместо того, чтобы стать COMMON (`0102`); программный растеризатор: слияние и очистка теней на D3D12 (`0099`, `0101`, `0103`), у частиц не спрашивают, растеризуются ли они программно (`0104`), буфер прямоугольников на каждый вьюпорт (`0105`); `surface_tool.cpp` собирается без SCU (`0105`) | — | — |
| **ядро** | Идентификация форка: тег возможности `mariner` в каждой сборке, имя сборки по умолчанию `mariner` | `OS.has_feature("mariner")` | все |
| **тесты** | покрытие doctest всего перечисленного, `tests/mariner/test_mariner_*.cpp`, тег `[Mariner]` | `scons tests=yes` | — |

Картинки (`docs/shots/`, по одной на патч, в каждой несколько панелей) — это кадры сквозных тестовых сцен, отрендеренные на
RTX 2070 Max-Q с Vulkan скриптом `mariner/tests/run_e2e.ps1 -Shots` и собранные скриптом
`mariner/tests/shots/compose.py` (прогон от 18.11.2026, `0104`: 69 из 71 сцены ok, остальные две исправлены в `0105`). Номера патчей здесь — серии 4.8; картинки сохранили номера серии 4.7.2.

Подробное описание каждого пункта (устройство, ограничения, примеры на GDScript, чек-листы ручного тестирования) находится в
`mariner/README.md` (на русском), протокол прогонов на ПК — в `mariner/docs/pc_checks.md`.
Сквозные тестовые сцены для lavapipe или реального GPU лежат в `mariner/tests/<group>/` (`run_e2e.ps1` запускает их все,
на Vulkan или D3D12).

### Кратко об API

**DLSS и генерация кадров (E2, E3)**

```gdscript
var sl = Engine.get_singleton("Streamline") if Engine.has_singleton("Streamline") else null
if sl and sl.get_capability(0):                   # STREAMLINE_CAPABILITY_DLSS
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_DLSS
	get_viewport().scaling_3d_scale = 0.66        # 1.0 DLAA, 0.66 качество, 0.58 баланс, 0.5 производительность, 0.33 ультрапроизводительность
	if sl.get_capability(1):                      # STREAMLINE_CAPABILITY_DLSS_G
		get_viewport().set("frame_generation", true)
		sl.set_parameter(4, 3)                    # STREAMLINE_PARAM_DLSS_G_FRAMES: 4x (2x на RTX 40)
```

Если DLSS выбран, но недоступен, движок пишет предупреждение в лог и переключается на билинейное масштабирование. Генерация кадров
работает только вместе с DLSS/DLAA и только в SDR: DLSS-G не поддерживает HDR-цепочку обмена FP16.

**Трассировка лучей в CompositorEffect (E5a)**

В `_render_callback` объект `RenderSceneBuffersRD` предоставляет `has_raytracing_scene()`, `get_raytracing_tlas()`,
`get_raytracing_instance_buffer()` (128 байт на экземпляр), `get_raytracing_material_buffer()` (96 байт на
экземпляр), `get_raytracing_instance_count()`, `get_raytracing_texture_uniform_set(shader, set)` и
`get_raytracing_textures()`. Маска лучей: биты 0–6 — это слои 1–7, бит 7 — слои 8–20. Прозрачные поверхности не
добавляются в TLAS. Код ShaderMaterial при попаданиях не выполняется: параметры материала читаются по имени (`albedo`,
`roughness`, `metallic`, `emission`, `texture_albedo`).

**Асинхронные вычисления (E6)**

```gdscript
var rd := RenderingServer.get_rendering_device()
var async: bool = rd.call("async_compute_begin")   # true: работа уходит во вторую очередь
var cl := rd.compute_list_begin()
# ... ресурсы, созданные с *_ASYNC_COMPUTE_BIT
rd.compute_list_end()
rd.call("async_compute_end")
```

Правило: всё, что основная очередь читает в кадре N, должно быть записано второй очередью в кадре N−1, поэтому используйте
двойную буферизацию. `async_compute_get_info()` показывает, что ушло во вторую очередь и почему что-то вернулось на
основную.

**Второй GPU (E8)**

```gdscript
# в рабочем потоке, не в главном
for d in RenderingServer.call("get_physical_devices"):
	print(d.index, " ", d.name, " ", d.type_name, " uma=", d.uma, " main=", d.is_main)
var rd: RenderingDevice = RenderingServer.call("create_local_rendering_device_on", 1)
# ... compute_list_* ; rd.submit(); rd.sync(); rd.buffer_get_data(buf); rd.free()
```

Данные передаются на основной GPU через системную RAM, поэтому держите результаты небольшими: поля и спектры, а не кадры. Ray query и
mesh-шейдеры включаются на локальном устройстве, только если это устройство их поддерживает. Локальные устройства не получают вторую
очередь из E6.

**Освещение и изображение (E12, E18, F1, F3)**

```gdscript
var env: Environment = $WorldEnvironment.environment
env.set("ddgi_enabled", true)             # Vulkan / D3D12 + ray query; иначе игнорируется
env.ssao_enabled = true
env.set("ssao_gtao", true)                # E18
env.set("ssao_gtao_thickness", 0.5)       # F1, метры; 0 = GTAO на основе горизонтов
env.set("color_grading_enabled", true)    # F3, Forward+
env.set("color_grading_temperature", 5600.0)
env.set("color_grading_shadows", Color(0.9, 0.95, 1.1))
```

**Статическая геометрия под управлением GPU (E25)**

```gdscript
for mi in get_tree().get_nodes_in_group("static_props"):
	mi.set("gpu_static", true)            # только подходящие MeshInstance3D; остальные идут обычным путём
print(RenderingServer.call("scenario_get_gpu_static_info", get_world_3d().scenario))
```

**Виртуализированная геометрия (V1–V5)**

```gdscript
# Кластерные LOD: один раз на меш (сохраняется вместе с ним); MeshInstance3D с ним рисует разрез, выбранный на GPU.
rock_mesh.call("build_cluster_lod")
# Камни: indirect MultiMesh, крошечные экземпляры растеризуются compute-шейдером и затеняются материалом visibility_resolve
# (шейдер: render_mode visibility_resolve; всё в fragment()).
RenderingServer.multimesh_allocate_data(mm, count, RenderingServer.MULTIMESH_TRANSFORM_3D, true, false, true)
RenderingServer.call("multimesh_set_indirect_view_culling", mm, true)    # разделение по размеру на экране (V5-T3)
RenderingServer.call("multimesh_set_indirect_shadow_culling", mm, true)  # также в тенях солнца (V5a)
RenderingServer.call("multimesh_set_software_raster", mm, true)
```

---

## Сборка

Никаких специальных флагов не нужно: любая сборка этого репозитория включает все расширения и идентифицирует себя как
форк.

### Windows (MSVC)

Требования: Git, Python 3 с `pip install scons`, Visual Studio 2022 Build Tools (C++).

```bat
scons platform=windows target=editor production=yes d3d12=yes vulkan=yes
scons platform=windows target=template_release production=yes d3d12=yes vulkan=yes
```

Всё это делает `mariner/build_windows.bat` (собирает форк, в котором лежит):
- проверяет инструменты;
- устанавливает зависимости D3D12 (Mesa NIR, Agility SDK);
- скачивает Streamline (`fetch_streamline.py`, с проверкой по SHA-256);
- включает Aftermath, если SDK помещён в `mariner/deps/` (`fetch_aftermath.py`);
- собирает редактор и шаблоны.

`build_windows.bat editor` собирает только редактор. `build_windows.bat tests` собирает с тестами и запускает их.

| опция SCons | по умолчанию | что |
|---|---|---|
| `use_streamline` | `yes` | DLSS, DLSS-G, Reflex, PCL; вне Windows отключается сама |
| `use_aftermath` | `no` | Nsight Aftermath. Нужны заголовки SDK в `thirdparty/aftermath/include`; без них сборка продолжается без Aftermath и выводит предупреждение |

### Linux → Windows (MinGW)

```sh
scons platform=windows use_mingw=yes target=editor d3d12=yes vulkan=yes production=yes lto=none
```

Mesa NIR для gcc ожидается в `bin/build_deps/mesa-x86_64-gcc`. Такая сборка медленнее, не имеет Agility SDK и
предназначена для проверки изменений.

### DLL рядом с исполняемым файлом

Без этих DLL движок работает как стоковый Godot, а возможности DLSS сообщают `false`.

* **Streamline 2.10.0** (production-DLL из `bin/x64/`
  [релиза SDK](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0)):
  `sl.interposer.dll`, `sl.common.dll`, `sl.dlss.dll`, `nvngx_dlss.dll`. Для E3 также нужны `sl.dlss_g.dll`,
  `nvngx_dlssg.dll`, `sl.reflex.dll`, `sl.pcl.dll` и `NvLowLatencyVk.dll`. Экспорт Godot их не копирует: при
  экспорте игры положите их рядом с исполняемым файлом вручную, вместе с `streamline.license.txt`,
  `nvngx_dlss.license.txt` и `reflex.license.txt`.
* **Aftermath**: `GFSDK_Aftermath_Lib.x64.dll`. Нужна только для `--debug-shaders`.

## Тесты

```sh
scons platform=<...> target=editor tests=yes
godot --test --headless --test-case="*Mariner*"
```

Тесты покрывают:
- язык шейдеров и компилятор (E1, E4, E7, E16);
- перечисления, свойства и их значения по умолчанию, настройки проекта, привязки ClassDB;
- путь «Streamline недоступен»;
- идентификацию форка;
- там, где доступен Vulkan (включая программный lavapipe): создание устройств и ресурсов для E6–E8 и список физических
  устройств;
- раскладки данных и CPU-математику функций рендеринга (E10–E25, F1, F3, M1, M2), например матрицу баланса белого.

Само изображение проверяется сквозными тестовыми сценами (`mariner/tests/`), а не через doctest.

На обычные сборки тесты не влияют.

`mariner/test_patches.sh [--repo <clone>] [--binary <godot built with tests=yes>]` проверяет
серию патчей в `mariner/patches/`:
- патчи чисто накладываются на `4.8-stable`;
- результат совпадает с деревом этого форка;
- проходят `git diff --check`, clang-format по изменённым строкам и тесты.

## Сторонний код

| | источник | лицензия |
|---|---|---|
| `thirdparty/streamline/` | NVIDIA Streamline SDK 2.10.0 (заголовки) | MIT; DLSS / DLSS-G / Reflex: лицензии NVIDIA на распространение |
| `drivers/streamline/` | портировано из NVIDIA-RTX/godot, плюс наши изменения (HUD-less, MFG, PCL) | MIT |
| `drivers/aftermath/` | портировано из NVIDIA-RTX/godot; SDK Aftermath не входит в репозиторий | MIT (код), лицензия NVIDIA (SDK) |
| `servers/rendering/renderer_rd/shaders/raytracing/`, `render_raytracing*`, `render_pathtracer*` | портировано из NVIDIA-RTX/godot, переработано под inline ray query | MIT |
| `shaders/effects/gtao.glsl` (E18), `shaders/effects/tonemap_gt7_inc.glsl` (E23) | портировано из [Spartan Engine](https://github.com/PanosK92/SpartanEngine), только из MIT-снимка `cb258a150` (более поздние коммиты под лицензией, отличной от MIT) | MIT |
| `shaders/effects/cas.glsl` (E23) | AMD FidelityFX CAS, в том виде, как используется в Spartan Engine | MIT |
| `thirdparty/amd-fsr3/` (E24) | AMD FidelityFX SDK 1.1.4: FSR 3.1 и генерация кадров, с 2 небольшими патчами | MIT |
| трассировка лучей на D3D12 (E5d) | основана на upstream PR Godot #118654 | MIT |
| mesh-шейдеры на D3D12 (E7b) | SPIRV-Cross (`thirdparty/spirv-cross` из Godot); DXC (`dxcompiler.dll`, `dxil.dll`) скачивается скриптом `install_d3d12_sdk_windows.py`, не входит в репозиторий | Apache 2.0; DXC: LLVM / NCSA |
| DAG кластеров (V1), маски на полях расстояний (AA2) | meshoptimizer и msdfgen, уже есть в `thirdparty/` Godot | MIT |

Всё остальное (E9–E25, F, G, M, AA, GB, L, V, AU) — наш собственный код, написанный по опубликованным статьям (программный
растеризатор — по Laine и Karras 2011 и Nanite 2021). Идеи из других движков
(CryEngine, X-Ray, Filament, Spartan после `cb258a150`) используются без копирования кода. В `COPYRIGHT.txt` перечислены все
сторонние файлы.

## Известные ограничения

* DLSS Ray Reconstruction не портирован.
* Mesh-шейдерам на D3D12 нужны `dxcompiler.dll` и `dxil.dll` рядом с исполняемым файлом (сборка кладёт их в `bin`).
* DLSS-G требует RTX 40/50, свежий драйвер и планирование GPU с аппаратным ускорением (HAGS). Не работает с
  HDR (цепочка обмена FP16). Вьюпорты, выводимые на экран самостоятельно поверх основного, DLSS-G
  считает интерфейсом.
* На D3D12 со Streamline устройство создаётся через `sl.interposer.dll`, и Agility SDK тогда не используется.
* Многопоточный рендеринг (`thread_model = Multi-Threaded`) со Streamline не тестировался.
* Статические GPU-батчи (E25) не отсекаются на GPU для теней точечных источников с двойным параболоидом и для XR; там они рисуются
  целиком. Плавно затухающие диапазоны видимости и `visibility_parent` оставляют экземпляр на обычном пути.
* Генерации кадров FSR 3 нужен V-Sync.
* Новые встроенные переменные фрагментного шейдера `SHEEN*` и `IRIDESCENCE*` принимаются в Compatibility, но не имеют там эффекта.
* Кластерные LOD (V2–V4) — только для одиночных `MeshInstance3D` (не MultiMesh, не скиннутых); MultiMesh сохраняет дискретные LOD.
  Стриминг держит копию индексов на CPU.
* Программный растеризатор (V5) использует первую поверхность меша, не более 127 таких MultiMesh за кадр; в его
  материале `vertex()` не выполняется. Тени spot и omni рисуют такие экземпляры как меши. Пока он не быстрее мешей:
  в нём у экземпляров нет LOD.
* Цветокоррекция (F3), эффекты объектива, размытие в движении, контактные тени, DDGI, ReSTIR и статические GPU-батчи —
  только Forward+.
* Зависящие от GPU части тестируются сборкой, doctest, сквозными тестовыми сценами на lavapipe и в игре на ПК с
  GPU NVIDIA RTX. AMD и Intel, включая встроенные GPU в роли второго GPU (E8), почти не тестировались.

## Ветки и обновление

* `master` — рабочая ветка: дерево 4.8-stable со всеми изменениями Mariner (до 17.12.2026 — 4.7.2-stable; то дерево
  сохранено в ветке `4.7.2`). Форк — отдельный репозиторий; игра
  ([mariner-simulator](https://github.com/shibisty/mariner-simulator)) использует редактор, собранный
  `mariner/build_windows.bat` (`mariner/bin/`).
* Те же изменения, по одному патчу на задачу, хранятся в `mariner/patches/` (`git am` поверх `4.8-stable`; последний
  патч, «port to Godot 4.8», — то, что потребовал переход с 4.7.2 сверх наложения серии).
  `mariner/test_patches.sh` проверяет, что серия даёт в точности дерево этого форка, за исключением README,
  `docs/shots/` и `mariner/`. В форке нет тегов upstream; получите базу один раз командой
  `git fetch --no-tags https://github.com/godotengine/godot.git tag 4.8-stable`.
* Переход на новую версию Godot: наложите серию патчей на новый тег, разрешите конфликты, перенесите результат в
  `master`, затем запустите `--test-case="*Mariner*"` и `test_patches.sh`.

## Поддержка

Если этот проект вам помогает, подумайте о том, чтобы поддержать его разработку на Patreon ❤️

[![Patreon](https://c5.patreon.com/external/logo/become_a_patron_button.png)](https://www.patreon.com/cw/shibisty)
