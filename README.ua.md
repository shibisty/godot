# Godot Engine — Mariner fork

[English](README.md) | [Русский](README.ru.md) | **Українська**

Форк [Godot Engine](https://github.com/godotengine/godot) для *Mariner Simulator* та наших майбутніх проєктів.
Він базується на **Godot 4.8-stable** (перехід з 4.7.2 — 17.12.2026) і додає розширення рендерингу та `RenderingDevice`:
- апскейлінг і генерація кадрів: DLSS, DLSS-G та Reflex, AMD FSR 3.1 і генерація кадрів FSR 3, динамічна роздільна здатність;
- трасування променів на Vulkan і D3D12 (DXR 1.1): трасувальник шляхів, DDGI-зонди з екранними зондами та трасованими відбиттями,
  ReSTIR для великої кількості джерел світла, тіні від сонця з трасуванням променів;
- віртуальна геометрія: кластерний LOD (DAG кластерів, що вибирається на GPU, у кадрі та в кожному тіньовому проході, з потоковим
  завантаженням сторінками), програмний обчислювальний растеризатор для дрібних інстансів (каменів) з буфером видимості, також у тінях;
- тіні: прокручуваний кеш тіней, карта тіней для окремого об'єкта, контактні тіні, кольорові напівпрозорі тіні;
- статична геометрія під керуванням GPU: відсікання, оклюзія та LOD на GPU;
- погода світу в матеріалах: карта зверху з оклюзією неба та укриттям, вологість, водяна плівка, сніг;
- деталізація без геометрії: фальшиві інтер'єри за вікнами, коробкові та октаедральні імпостори, теселяція зі справжнім
  зміщенням, планарні відбиття, поверхневі декалі поверх тонкого G-буфера;
- згладжування альфа-вирізів (аналітична облямівка, маски з полем відстаней) та субпіксельних дротів;
- постобробка: GTAO, розмиття в русі, відблиски об'єктива, глибина різкості зі збиранням, гістограмна автоекспозиція, кольорокорекція;
- матеріали: дифузія з багаторазовим розсіюванням, мікрозатінення, sheen, тонкоплівкова іризація, фізичне заломлення, пресети F0 металів;
- `RenderingDevice`: асинхронні обчислення, mesh-шейдери (Vulkan і D3D12), обчислення на другому GPU;
- потокове завантаження mip-рівнів текстур;
- 3D-аудіо: поглинання повітрям, затримка поширення, фільтри для кожного голосу, точне згасання реверберації, згорткова реверберація;
- виправлення помилок стандартного Godot.

## Наші проєкти

- [Game Model Viewer](https://chromewebstore.google.com/detail/game-model-viewer/fekpkhcdiimdfjhiamaadhpmfiikknof) — перегляд ігрових ресурсів у Chrome.
- [Godot fork](https://github.com/shibisty/godot) — цей репозиторій.

## Підтримка

Якщо ці проєкти вам допомагають, ви можете підтримати їхню розробку на Patreon ❤️

[![Patreon](https://c5.patreon.com/external/logo/become_a_patron_button.png)](https://www.patreon.com/cw/shibisty)

Оригінальний README Godot міститься у [`README.godot.md`](README.godot.md). Ліцензія та сама, MIT
([`LICENSE.txt`](LICENSE.txt)). Сторонні SDK зберігають власні ліцензії (див. «Сторонній код»).

**Сумісність.** Проєкт, написаний для стандартного Godot 4.8, відкривається та запускається в цьому форку без змін. Нові можливості
діють лише там, де їх увімкнено: режими рендерингу шейдерів, налаштування проєкту, властивості вузлів, в'юпортів та оточення, нові
методи. Нові значення переліків додано в кінець. Більшість можливостей працюють лише у Forward+; Mobile і Compatibility зберігають
стандартну поведінку, за винятком перелічених нижче пунктів.

Винятки, де стандартний проєкт виглядає або поводиться інакше:
- **M1 і M2 увімкнені за замовчуванням** (`rendering/shading/overrides/multiscatter_diffuse`, `micro_shadowing`):
  матеріали зі стандартною дифузією Burley та матеріали з AO-картою освітлюються трохи інакше, у Forward+ і Mobile.
  Щоб отримати стандартне затінення, вимкніть ці два налаштування. Multi-bounce AO (наш M3 на 4.7) — власний у Godot 4.8.
- **Виправлення помилок стандартного Godot** (E9, E14a, E16, E25c, `0038`, `0048`, `0051`, `0097`) змінюють поведінку там, де стандартний Godot працював неправильно: витоки, читання
  за межами буферів, втрачені набори uniform, відсутні проходи глибини.
- **Виправлення аудіо (AU2–AU4)**: `audio/driver/output_latency` враховується WASAPI, новий 3D-голос одразу потрапляє на шину
  реверберації області, а сухий сигнал залишається на своїй шині, коли область лише додає реверберацію.

### Визначення форку

Кожна збірка цього форку містить розширення, тому його можна розпізнати без жодних спеціальних прапорців збірки:

* тег можливості **`mariner`** присутній завжди: у редакторі, в шаблонах експорту та з будь-яким `BUILD_NAME`;
* назва збірки за замовчуванням — `mariner` (`Engine.get_version_info().build`). Встановлення `BUILD_NAME` перевизначає її, тому
  не покладайтеся лише на назву збірки.

```gdscript
var mariner := OS.has_feature("mariner")
# Щоб перевірити конкретну можливість, звертайтеся до API напряму. У стандартному Godot цього методу немає:
var has_mesh := ClassDB.class_has_method("RenderingDevice", "draw_list_draw_mesh_tasks")
```

Тег можливості також працює в перевизначеннях налаштувань проєкту, наприклад `rendering/foo.mariner = true`.

Перевіряйте нові методи через `ClassDB` / `Engine.has_singleton` і викликайте їх через `call()`. Тоді той самий код гри
працюватиме і на стандартному Godot.

---

## Чим відрізняється від ванільного 4.8

| # | що | основний API | драйвери |
|---|---|---|---|
| **E1** | Вбудована змінна вершинного шейдера `PREVIOUS_FRAME` та `render_mode motion_vectors_transparent`: правильні вектори руху для поверхонь із вершинною анімацією та прозорих поверхонь. З ними TAA, FSR2 і DLSS не розмазують воду й піну | мова шейдерів | Forward+ (у Mobile/Compatibility `PREVIOUS_FRAME` завжди `false`) |
| **E2** | **NVIDIA DLSS Super Resolution / DLAA** через NVIDIA Streamline 2.10.0. Перенесено з [NVIDIA-RTX/godot](https://github.com/NVIDIA-RTX/godot) (гілка `nvidia-pt-dlss`) | `Viewport.SCALING_3D_MODE_DLSS` (= 6), синглтон `Streamline`, `rendering/streamline/*` | Forward+, D3D12 і Vulkan, Windows |
| **E2b** | **NVIDIA Nsight Aftermath** (дампи збоїв GPU) та маркери проходів для PIX / Nsight / RenderDoc | командний рядок `--debug-shaders`, `--gpu-markers`; SCons `use_aftermath` | D3D12, Vulkan |
| **E3** | **DLSS Frame Generation** (включно з Multi Frame Generation 3x/4x), **Reflex**, **PCL**. Наше доповнення: колір без HUD, щоб інтерфейс не інтерполювався | `Viewport.frame_generation`, `RenderingServer.viewport_set_frame_generation`, `rendering/streamline/reflex_mode`, `reflex_frame_limit_us`, `frame_generation_frames` | лише гра (не редактор), D3D12 і Vulkan, Windows |
| **E4** | **Пізній непрозорий прохід**, `render_mode opaque_late`. Матеріал читає екран і глибину та все одно залишається непрозорим: записує глибину, нормалі та вектори руху. Потрібно для води з видимою товщею | мова шейдерів; `RenderSceneBuffersRD.get_opaque_late_color/depth` | Forward+ |
| **E5a** | **Сцена для трасування променів**: на Vulkan увімкнено ray query та descriptor indexing, refit BLAS, масиви текстур змінної довжини (bindless). TLAS для кожного в'юпорта будується з мешів, MultiMesh і скінованих мешів, з даними геометрії та матеріалів, для власних `CompositorEffect` | `rendering/raytracing/scene_acceleration_structures`, `Viewport.raytracing_scene_*`, `RenderSceneBuffersRD.get_raytracing_*`, `RD.blas_update` | Vulkan; D3D12 (E5d) |
| **E5c** | **Трасувальник шляхів** (фоторежим). Логіку трасувальника шляхів NVIDIA (BRDF, NEE, туман) перенесено в один обчислювальний шейдер з inline ray query по TLAS з E5a. Наші доповнення: накопичення між кадрами, ліміт семплів, обмеження «світлячків», растрове небо, вода як діелектрик (`rt_ior`, карти нахилів `rt_wave_*`, піна `rt_foam_*`), растровий об'ємний туман<br><img src="docs/shots/0009.png" height="96"> | `Environment.pathtracing_*`, `RenderingServer.environment_set_pathtracing[_accumulation]`, `Viewport.get_pathtracing_sample_count()`, `reset_pathtracing()` | Vulkan, D3D12 (E5d) |
| **E6** | **Асинхронні обчислення**: друга, лише обчислювальна черга GPU. Синхронізується часовими семафорами (Vulkan 1.2) або fence-об'єктами (D3D12). Робота, яку небезпечно відправляти в другу чергу, автоматично виконується в основній | `RD.async_compute_begin/end`, `async_compute_is_supported/is_active/set_enabled/get_info`, `TEXTURE_USAGE_ASYNC_COMPUTE_BIT`, `BUFFER_CREATION_ASYNC_COMPUTE_BIT`, `rendering/rendering_device/async_compute` | D3D12, Vulkan |
| **E7** | **Mesh- і task-шейдери** в `RenderingDevice` (`VK_EXT_mesh_shader`): секції `#[task]` / `#[mesh]`, конвеєри без вхідних вершин | `SHADER_STAGE_TASK/MESH`, `RDShaderSource.source_task/source_mesh`, `draw_list_draw_mesh_tasks[_indirect[_count]]`, `SUPPORTS_MESH_SHADER[_INDIRECT_COUNT]`, `LIMIT_MAX_MESH_*` | Vulkan; D3D12 (E7b); Metal: заглушки |
| **E8** | **Обчислення на другому GPU** (зазвичай це інтегрований GPU поряд із дискретним): список фізичних пристроїв та локальний `RenderingDevice` на будь-якому з них. Локальні пристрої обходять Streamline, Aftermath і XR | `RenderingServer.get_physical_devices()`, `RenderingServer.create_local_rendering_device_on(index)` | Vulkan, D3D12 |
| **E9** | Виправлення: витік буфера команд непрямого MultiMesh (і його втрата при перевиділенні); збій під час виходу, коли callback асинхронного зчитування RD є GDScript-лямбдою | `RenderingDevice::buffer_is_valid()` (C++) | усі |
| **E10** | **Кеш спрямованих тіней**: статична геометрія кожного каскаду рендериться один раз і використовується повторно, динамічні об'єкти домальовуються поверх щокадру<br><img src="docs/shots/0015.png" height="96"> | `GeometryInstance3D.shadow_cache_mode`, `rendering/lights_and_shadows/directional_shadow/cache*` | Forward+ |
| **E10b** | **Карта тіней для окремого об'єкта** вздовж напрямку сонця, що щокадру припасовується до об'єкта (корабель)<br><img src="docs/shots/0016.png" height="96"> | `DirectionalLight3D.object_shadow_layers/_size/_from_cascade` | Forward+ |
| **E11** | *Прибрано на 4.8*: у Godot 4.8 власні екранні контактні тіні | `Light3D.shadow_contact_shadows_allow`, `rendering/lights_and_shadows/contact_shadow/*` (4.8) | — |
| **E12** | **DDGI**: зонди опромінення з трасуванням променів. Світова сітка прокручується разом із камерою, плюс сітка в системі координат корабля. Зонди виходять зі стін. Небо та джерела світла зберігаються в окремих каналах із множниками, що змінюються на льоту. Нескінченна площина моря, в яку влучають промені зондів. Замінники, видимі лише для трасування променів<br><img src="docs/shots/0018.png" height="96"> | `Environment.ddgi_*`, `DDGIVolume3D`, `GeometryInstance3D.raytracing_mode/raytracing_opacity`, `RS.environment_set_ddgi_sea` | Vulkan, D3D12 + ray query |
| **E13** | **Оклюзійне відсікання всіх інстансів** за глибиною попередніх кадрів (оклюдери не потрібні), з репроєкцією на CPU<br><img src="docs/shots/0024.png" height="96"> | `Viewport.use_hiz_occlusion_culling`, `hiz_occlusion_reference`, `hiz_occlusion_reference_radius`, `rendering/occlusion_culling/use_hiz_occlusion_culling` | Forward+ |
| **E14** | Instance uniform займають лише ті слоти, які використовують (стандартно: 16 на інстанс, ≤ 4096 інстансів). Інстанси непрямого MultiMesh відсікаються на GPU для кожного тіньового проходу<br><img src="docs/shots/0025.png" height="96"> <img src="docs/shots/0026.png" height="96"> | `RS.multimesh_set_indirect_shadow_culling` | RD-рендерери / Forward+ |
| **E15** | **Розмиття в русі** за векторами руху; **відблиски об'єктива** (привиди, гало, зірка від сонця) та **бруд на об'єктиві**<br><img src="docs/shots/0027.png" height="96"> <img src="docs/shots/0028.png" height="96"> | `CameraAttributes.motion_blur_*`, `lens_flare_*`, `lens_dirt_*` | Forward+ |
| **E16** | **Самозатінення паралакс-оклюзії** та зміщення глибини в BaseMaterial3D, основне джерело світла у `fragment()`. Виправлення стандартної помилки: шейдер, що записує `DEPTH`, отримує власний прохід глибини<br><img src="docs/shots/0029.png" height="96"> | `BaseMaterial3D.heightmap_self_shadow/_strength`, `heightmap_depth_offset`; `MAIN_LIGHT_DIRECTION`, `MAIN_LIGHT_SHADOW` | Forward+, Mobile |
| **E17** | *Прибрано на 4.8*: у Godot 4.8 власне потокове завантаження текстур | `rendering/textures/streaming/*` (4.8) | — |
| **E18** | **GTAO з bent normals** (перенесено зі Spartan Engine, MIT): небо та зонди семплюються вздовж зігнутої нормалі, конусна спекулярна оклюзія, multi-bounce<br><img src="docs/shots/0031.png" height="96"> | `Environment.ssao_gtao`, `ssao_bent_normals`, `RS.environment_set_ssao_gtao` | Forward+ |
| **E19** | **Динамічна роздільна здатність**: утримує заданий час кадру GPU, змінюючи масштаб 3D<br><img src="docs/shots/0032.png" height="96"> | `Viewport.dynamic_resolution_*`, `rendering/scaling_3d/dynamic_resolution/*` | усі |
| **E20** | **ReSTIR DI**: багато джерел світла з тінями на основі трасування променів та денойзером. **E20b–d**: трасовані тіні від сонця й місяця, включно з водою з E4, за бажанням лише за межами карт тіней. **E20e**: тіньові промені виконують альфа-тест (листяні картки, сітки) та враховують `raytracing_opacity`<br><img src="docs/shots/0037.png" height="96"> <img src="docs/shots/0041.png" height="96"> | `Light3D.light_restir`, `Environment.restir_*`, `DirectionalLight3D.restir_shadow_mode` | Vulkan, D3D12 + ray query |
| **E21** | **Кольорові напівпрозорі тіні** від сонця (скло, вітрила)<br><img src="docs/shots/0033.png" height="96"> | `GeometryInstance3D.shadow_translucent`, `rendering/lights_and_shadows/directional_shadow/translucent_shadow_size` | Forward+ |
| **E22** | **Колізії GPU-частинок у екранному просторі**<br><img src="docs/shots/0034.png" height="96"> | `GPUParticles3D.collision_screen_space` | Forward+ |
| **E23** | **Тонмапер Gran Turismo 7** (зі Spartan Engine, MIT), зернистість плівки, хроматична аберація, дисторсія об'єктива, підвищення різкості AMD CAS<br><img src="docs/shots/0036.png" height="96"> | `Environment.TONE_MAPPER_GT7`, `CameraAttributes.image_*` | GT7: усі три рендерери; решта: Forward+ |
| **E24** | Апскейлер **AMD FSR 3.1** та **генерація кадрів FSR 3** (FidelityFX SDK 1.1.4, MIT)<br><img src="docs/shots/0038.png" height="96"> <img src="docs/shots/0039.png" height="96"> | `Viewport.SCALING_3D_MODE_FSR3` (= 7), `Viewport.frame_generation` | апскейлер: Forward+; генерація кадрів: Vulkan, D3D12 (E24c), з V-Sync |
| **E25** | **Статична геометрія під керуванням GPU**: відповідні меші групуються в батчі. Для кожного інстанса на GPU: відсікання за пірамідою видимості, оклюзія за Hi-Z з E13 або за оклюдерами, LOD меша, діапазон видимості. Виправлення стандартної помилки: непрямий MultiMesh з LOD читав за межами буфера індексів LOD<br><img src="docs/shots/0044.png" height="96"> | `GeometryInstance3D.gpu_static`, `RS.scenario_get_gpu_static_info()`, `RS.multimesh_set_indirect_view_culling` | Forward+ |
| **F1** | **GTAO з бітовою маскою видимості** (Therrien et al. 2023): припущена товщина того, що є на екрані, тому тонкі об'єкти не відкидають темних ореолів<br><img src="docs/shots/0047.png" height="96"> | `Environment.ssao_gtao_thickness` | Forward+ |
| **F2** | **Глибина різкості зі збиранням**: половинна роздільна здатність, тайли CoC з ближньою дилатацією, кільця у формі апертури, шар фону без розтікання на різкіші ближчі об'єкти (без ореолів), шар переднього плану, що розмивається поверх того, що за ним, диски боке від яскравих точок<br><img src="docs/shots/0051.png" height="96"> | `rendering/camera/depth_of_field/depth_of_field_mode` (за замовчуванням Gather) | Forward+, один вид |
| **F3** | **Кольорокорекція** в лінійному світлі: баланс білого (кельвіни, відтінок), тіні / середні тони / світлі ділянки, ASC CDL в ACEScct, насиченість; відображення гами зі збереженням відтінку після тонмапера | `Environment.color_grading_*`, `RS.environment_set_color_grading` | Forward+ |
| **F3b** | **Нічний зір** (зсув Пуркіньє) в кольорокорекції: нижче певної яскравості сцени кольори згасають у бік тонованої скотопічної яскравості<br><img src="docs/shots/0049.png" height="96"> | `Environment.color_grading_night_vision*`, `RS.environment_set_color_grading_night_vision` | Forward+ |
| **F3c** | **Інструменти кольорокорекції**: мікшер каналів, контраст навколо середнього сірого (ACEScct), vibrance, поканальні криві (гама тіней, середня точка, масштаб світлих ділянок)<br><img src="docs/shots/0052.png" height="96"> | `Environment.color_grading_mixer_*`, `_contrast`, `_vibrance`, `_curves_*`; `RS.environment_set_color_grading_channel_mixer` / `_curves` | Forward+ |
| **G1a** | **Карта зверху та оклюзія неба**: глибина сцени згори навколо кожної камери (кроками в цілі тексели), а розсіяне світло неба / кольору та відбиття неба на її основі затемнюються під дахами, палубами й мостами, між стінами, на вулицях і в долинах (як height map AO у CryEngine). Навіси та стіни розрізняються; не діє там, де застосовуються SDFGI, VoxelGI, lightmap або DDGI<br><img src="docs/shots/0054.png" height="96"> | `Environment.overhead_map_*`, `RS.environment_set_overhead_map` | Forward+ |
| **G1b** | **Оклюзія неба та укриття в шейдерах**: вбудовані змінні фрагментного шейдера `SKY_OCCLUSION` (видимість неба з карти зверху) та `OVERHEAD_COVER` (1 під дахом, палубою чи мостом: без дощу та снігу), входи VisualShader; 1 / 0 без карти<br><img src="docs/shots/0055.png" height="96"> | мова шейдерів, VisualShader | Forward+ (Mobile, Compatibility: значення за замовчуванням) |
| **G1c** | **Частинки стикаються з картою зверху** поза кадром: дощ і сніг падають на дахи, палуби та землю без вузлів колізії; частинки під укриттям не переносяться на нього | `GPUParticles3D.collision_overhead_map`, `RS.particles_set_overhead_map_collision` | Forward+ |
| **G2** | **Гістограмна автоекспозиція**: логарифм яскравості у 64 кошиках, середнє між двома перцентилями (темнішу половину та найяскравіші 2 % - сонце, лампи, вікна - за замовчуванням відкинуто), зважене до центру, окрема швидкість адаптації до темніших сцен; та сама яскравість 1x1, яку читає тонмапер<br><img src="docs/shots/0057.png" height="96"> | `CameraAttributes.auto_exposure_mode`, `_low_percentile`, `_high_percentile`, `_center_weight`, `_speed_dark`; `RS.camera_attributes_set_auto_exposure_histogram` | Forward+ (Mobile: середнє) |
| **G3** | **Об'єми обрізання світла**: коробка в просторі джерела світла, за межами якої omni-, spot- або площинне джерело не світить (лампа в каюті не освітлює палубу крізь корпус); освітлення поверхонь та об'ємний туман; коробка в редакторі; обрізані джерела залишаються растеризованими<br><img src="docs/shots/0058.png" height="96"> | `Light3D.clip_volume_enabled`, `_offset`, `_size`; `RS.light_set_clip_volume` | Forward+, Mobile |
| **G4** | **Мокрі матеріали**: вологість світу (`WETNESS` у шейдерах), яку задає погода гри; пористі поверхні темнішають, водяна плівка їх згладжує (менше на крутих гранях), калюжі на рівній землі нижче певного рівня карти висот; сухо під укриттям (`OVERHEAD_COVER`)<br><img src="docs/shots/0059.png" height="96"> | `Environment.wetness`, `BaseMaterial3D.wetness_*`, `RS.environment_set_wetness` | Forward+, Mobile (без укриття) |
| **G5a** | **Фальшиві інтер'єри за вікнами** (interior mapping): кімната-коробка за кожним вікном UV-сітки, видима з правильною перспективою, з атласу зображень кімнат (випадкова кімната для кожного вікна та інстанса), скло зверху, освітлені вікна вночі<br><img src="docs/shots/0060.png" height="96"> | `BaseMaterial3D.interior_*` | усі |
| **G5b** | **Коробкові імпостори**: далека модель малюється як її обмежувальна коробка - колір, нормалі та рельєф кожної грані у квадратному атласі, глибокий паралакс трасує в ньому промінь погляду (справжній промінь, бінарний пошук, силует за рельєфом, глибина для перетинів і карт тіней); запікач та інструмент редактора<br><img src="docs/shots/0061.png" height="96"> | `BoxImpostorBaker`, `BaseMaterial3D.heightmap_impostor`, Project > Tools > Bake Box Impostor | усі (запікання: Forward+) |
| **G5c** | **Коробкові імпостори за візуальною оболонкою**: промінь погляду трасується крізь коробку по рельєфах усіх граней одночасно - внутрішні кути та стіни, які одна грань бачить з ребра, виглядають правильно (Г-подібні будівлі, ніші)<br><img src="docs/shots/0062.png" height="96"> | `BaseMaterial3D.heightmap_impostor_faces`, `BoxImpostorBaker.hull` | усі |
| **G6** | **Планарні відбиття**: віддзеркалена в площині камера рендерить сцену (сирий HDR, обрізаний по площині апаратними відстанями відсікання), поверхні площини читають її в екранному просторі - дзеркала, скло, мокрі палуби, спокійна вода без трасування променів<br><img src="docs/shots/0063.png" height="96"> | `PlanarReflection3D`, `BaseMaterial3D.planar_reflection_*`, `REFLECTION`, `RS.camera_set_clip_plane` / `camera_set_raw_output`, `RD::SUPPORTS_CLIP_DISTANCE` | усі |
| **G7** | **Теселяція та зміщення**: меш теселюється один раз до заданої довжини ребра (без T-стиків, за бажанням зі згладжуванням Фонга), вершинний шейдер зміщує його за картою висот із нормаллю рельєфу на піксель, LOD, побудовані на зміщеній формі, спрощують її з відстанню - справжнє зміщення без апаратних теселяційних шейдерів<br><img src="docs/shots/0064.png" height="96"> | `BaseMaterial3D.displacement_*`, `MeshTessellator`, MeshInstance3D > Mesh > Tessellate Mesh... | усі |
| **G4b** | **Сніг**: сніг світу лежить на тому, що дивиться вгору (з деталями карти нормалей), аж до найкрутішого схилу, на якому він тримається, спершу в низьких місцях карти висот, під укриттям його немає; вологість і сніг також у рендерері Compatibility<br><img src="docs/shots/0065.png" height="96"> | `Environment.snow`, `SNOW`, `BaseMaterial3D.snow_*`, `RS.environment_set_snow` | усі |
| **G7b** | **Шейдерні можливості форку у VisualShader**: справжнє зміщення та нормаль рельєфу як вузли, вихід планарного відбиття, вологість і сніг світу як входи<br><img src="docs/shots/0066.png" height="96"> | `VisualShaderNodeDisplace`, `VisualShaderNodeHeightNormal`, вихід Reflection, входи wetness / snow | усі |
| **G5d** | **Штори та жалюзі** у вікнах фальшивих інтер'єрів: засунуті або опущені на випадкову величину в кожному вікні, освітлені з кімнати<br><img src="docs/shots/0067.png" height="96"> | `BaseMaterial3D.interior_curtains` / `_blinds` / `_curtain_color` | усі |
| **G6b** | **PlanarReflection3D у редакторі**: гізмо з маніпуляторами розміру, попередній перегляд відбиття камерою редактора (сцена не змінюється); відбиття не рендериться, поки дзеркала не видно | `PlanarReflection3D.is_in_view` | усі |
| **G7c** | **Mip-рівень карти зміщення**, вибраний для теселяованого меша (приблизно тексель на ребро), задається командою Tessellate Mesh...<br><img src="docs/shots/0069.png" height="96"> | `MeshTessellator.get_displacement_texture_lod` | усі |
| **E13b** | **Піраміда глибини кадру** для ефектів та відсікання на GPU: кожен mip-рівень діапазону глибини (найдальша, найближча), будується на вимогу<br><img src="docs/shots/0070.png" height="96"> | `RenderSceneBuffersRD.get_hiz` | Forward+, Mobile |
| **E14c** | **Другий vec4 власних даних** для кожного інстанса MultiMesh (`INSTANCE_CUSTOM2`)<br><img src="docs/shots/0071.png" height="96"> | `MultiMesh.use_custom_data2`, `RS.multimesh_instance_set_custom_data2` | Forward+, Mobile |
| **G5e** | **Октаедральні імпостори з глибиною** для далеких кранів, щогл, кораблів: один квад, змішування 3 кадрів із паралакс-трасуванням, освітлювані нормалі, справжні глибина й тіні; запікання в редакторі<br><img src="docs/shots/0072.png" height="96"> | `OctahedralImpostorBaker` | Forward+, Mobile, Compatibility |
| **E10c** | **Прокручувані тіньові каскади**: каскад, що рухається разом із камерою, зсуває свою кешовану глибину та домальовує лише відкриті смуги; зображення таке саме, як при повному перемальовуванні<br><img src="docs/shots/0073.png" height="96"> | `rendering/lights_and_shadows/directional_shadow/cache_scrolling` | Forward+ |
| **E5d** | **Трасування променів на D3D12** (DXR 1.1): трасувальник шляхів, DDGI, ReSTIR та трасовані тіні, як на Vulkan. На основі upstream PR #118654 (нова Mesa); буфери мешів як масив storage-буферів замість адрес, bindless-текстури з waterfall по неоднорідних індексах | `RenderSceneBuffersRD.get_raytracing_geometry_buffers` | D3D12 |
| **E7b** | **Mesh- і task-шейдери на D3D12** (mesh shader tier 1, SM 6.5): SPIR-V → HLSL (SPIRV-Cross) → DXIL (DXC, `dxcompiler.dll` поряд із виконуваним файлом), `DispatchMesh` та `ExecuteIndirect` | як E7 | D3D12 |
| **E24c** | **Генерація кадрів FSR 3 на D3D12**: другий present ланцюжка обміну в драйвері D3D12 | `Viewport.frame_generation` | D3D12 |
| **AA1** | **Аналітичний край альфа-вирізу**: повністю покрита середина залишається непрозорою, край змішується в прозорому проході, на великій відстані покриття береться з mip-рівня (далека трава не зникає). Без MSAA та без історії; найкраще разом із FSR 3.1<br><img src="docs/shots/0083.png" height="96"> | `BaseMaterial3D.ALPHA_ANTIALIASING_FRINGE`, `render_mode alpha_fringe` | Forward+, Mobile (AA4) |
| **AA2** | **Альфа-маски з полем відстаней**: маски albedo / SDF / MSDF, запечені з альфи (msdfgen); контур листка залишається різким при збільшенні. Трасувальник шляхів, DDGI та ReSTIR перевіряють ту саму маску<br><img src="docs/shots/0084.png" height="96"> | `BaseMaterial3D.alpha_mask_mode`, `alpha_mask_texture`, `bake_alpha_mask()` | усі |
| **AA3** | **Згладжені дроти** (Persson's wires): циліндр уздовж локальної осі Y, тонший за піксель, малюється завширшки в пів пікселя, а нестача товщини передається прозорістю; такелаж і поручні не розпадаються на точки й не мерехтять<br><img src="docs/shots/0085.png" height="96"> | `BaseMaterial3D.wire_antialiasing` (з `TRANSPARENCY_ALPHA`) | усі |
| **AA4** | Облямівка з AA1 у рендерері Mobile; перехід на альфу mip-рівня на рівнях 0…2<br><img src="docs/shots/0086.png" height="96"> | як AA1 | Mobile |
| **GB1** | **Тонкий G-буфер**: на запит попередній прохід глибини Forward+ також записує albedo та клас поверхні<br><img src="docs/shots/0087.png" height="96"> | `CompositorEffect.needs_gbuffer`, `BaseMaterial3D.surface_class`, `SURFACE_CLASS` | Forward+ |
| **GB2–GB3** | **Поверхневі декалі**: сліди ніг, колії та кратери змінюють висоту (нормаль), вологість, шорсткість і колір будь-якої поверхні під ними; висоти, що перекриваються, додаються, реакція залежить від класу поверхні<br><img src="docs/shots/0088.png" height="96"> | `render_mode surface_decal` | Forward+ |
| **G4c** | **Водяна плівка**: матеріал записує частку свого мікрорельєфу, що перебуває під водою; потім Forward+ згладжує шорсткість, як для води на шорсткій поверхні (Френель у бік горизонту). Вологість декалей використовує ту саму модель<br><img src="docs/shots/0089.png" height="96"> | `WET_FILM` | Forward+ |
| **L1** | **Екранні зонди DDGI**: зонд на кожні 16 (8) пікселів видимої поверхні, промені крізь TLAS, влучання читають освітлений попередній кадр; контактне відбите світло та оклюзія неба поверх сіток DDGI<br><img src="docs/shots/0090.png" height="96"> | `Environment.ddgi_screen_probes_enabled` | Vulkan, D3D12 + ray query |
| **L2** | **Відбиття**: трасовані глянцеві відбиття до певної шорсткості (промінь на 2×2 пікселі, накопичення та фільтр уздовж поверхні), спекулярна складова шорстких поверхонь з екранних зондів замість неба<br><img src="docs/shots/0091.png" height="96"> | `Environment.ddgi_reflections_max_roughness` | Vulkan, D3D12 + ray query |
| **V1** | **Кластерний LOD — DAG кластерів** (meshoptimizer): кластери по 128 трикутників, групи спрощуються рівень за рівнем із зафіксованими межами; будь-який поріг похибки розрізає меш без дірок. Зберігається разом із мешем | `ArrayMesh.build_cluster_lod()` | — (CPU) |
| **V2** | **Кластерний LOD на GPU**: для `MeshInstance3D` з DAG обчислювальний прохід щокадру вибирає розріз за похибкою на екрані (список камери в піраміді видимості), малюється як звичайна поверхня через непрямі виклики малювання<br><img src="docs/shots/0096.png" height="96"> | `mesh_lod_threshold` | Forward+ |
| **V3** | **Кластерний LOD у тінях**: кожен тіньовий прохід має власний розріз (похибка менша за тексель його карти; каскади у світових одиницях, тому кеш E10 залишається дійсним), відсікається за своїми площинами, також для мешів поза кадром; один спільний буфер індексів, що записується на GPU<br><img src="docs/shots/0097.png" height="96"> | — | Forward+ |
| **V4** | **Потокове завантаження кластерного LOD**: кластери в спільному пулі GPU, сторінки (групи DAG) завантажуються за запитами відбору (асинхронний зворотний зв'язок, бюджет на кадр), корені завжди резидентні, витіснення за віком; поки сторінка не надійшла, малюється грубіший предок, без тріщин<br><img src="docs/shots/0098.png" height="96"> | `rendering/mesh_lod/cluster_streaming/pool_size_mb`, `RS.cluster_streaming_get_stats()` | Forward+ |
| **V5-T1** | **Програмний растеризатор — буфер видимості**: дрібні трикутники MultiMesh (камені) растеризуються обчислювальним шейдером (функції ребер, атомарні операції з глибиною та корисними даними) в буфер видимості в'юпорта; апаратні проходи камери їх пропускають<br><img src="docs/shots/0093.png" height="96"> | `MultiMesh.software_raster` | Forward+ |
| **V5-T2** | **Затінення з буфера видимості**: програмно растеризовані інстанси затінюються звичайним матеріалом Godot — екранний прямокутник об'єкта в попередньому та непрозорому проходах, атрибути пікселя з буфера, потім світло, тіні, GI та туман, як для будь-якої поверхні<br><img src="docs/shots/0094.png" height="96"> | `render_mode visibility_resolve` | Forward+ |
| **V5-T3** | **Розподіл за розміром на екрані**: непрямий MultiMesh із `software_raster` та відсіканням виду на GPU (E25) віддає програмному растеризатору лише інстанси до 32 пікселів (після відсікання за пірамідою видимості та Hi-Z), решта малюється як меші з LOD<br><img src="docs/shots/0095.png" height="96"> | `RS.multimesh_set_indirect_view_culling` | Forward+ |
| **V5a** | **Програмний растеризатор у тінях**: у каскадах сонця та карті окремого об'єкта інстанси до 32 текселів растеризуються обчислювальним шейдером, а їхня глибина зливається з картою тіней; решта — як меші<br><img src="docs/shots/0100.png" height="96"> | `RS.multimesh_set_indirect_shadow_culling` + `software_raster` | Forward+ (spot, omni: меші) |
| **M1–M2** | **Матеріали** за доповіддю "Material Advances in Call of Duty: WWII" (Chan 2018): дифузія з багаторазовим розсіюванням, мікрозатінення прямого світла за AO матеріалу | `rendering/shading/overrides/multiscatter_diffuse`, `micro_shadowing` (увімкнені за замовчуванням) | Forward+, Mobile |
| **M6** | **Sheen** (тканина): пелюстка Charlie (Estevez and Kulla 2017), енергія для якої забирається з базового шару<br><img src="docs/shots/0048.png" height="96"> | `BaseMaterial3D.sheen_*`; вбудовані змінні фрагментного шейдера `SHEEN`, `SHEEN_ROUGHNESS` | Forward+, Mobile |
| **F5** | **Тонкоплівкова іризація** (Belcour and Barla 2017): олія на воді, кольори мінливості від нагрівання | `BaseMaterial3D.iridescence_*`; `IRIDESCENCE`, `IRIDESCENCE_IOR`, `IRIDESCENCE_THICKNESS` | Forward+, Mobile |
| **F6** | **Фізичне заломлення**: показник заломлення, товщина пластини, поглинання за Бером-Ламбертом, Френель на межі середовищ | `BaseMaterial3D.refraction_physical`, `refraction_ior`, `refraction_thickness`, `refraction_absorption_color/_distance` | Forward+, Mobile |
| **M4, M8** | Переорієнтоване накладання нормалей (reoriented normal mapping) для детальної нормалі; виміряні F0 13 металів | `BaseMaterial3D.detail_normal_rnm`, `BaseMaterial3D.get_metal_albedo(Metal)` | усі |
| **M5** | Оклюзія за висотою та западинами з карти нормалей, для матеріалів без AO-карти | `Image.normal_map_to_height()`, `Image.normal_map_to_cavity()` | — (CPU) |
| **F4** | Обмежувач шорсткості (спекулярне згладжування) під темпоральним апскейлером вимірює дисперсію нормалей у вихідних пікселях | `rendering/anti_aliasing/screen_space_roughness_limiter/*` | Forward+, Mobile |
| **DG-M** | **Замінники з розсіюванням для DDGI** (крона дерева): частина світла, яку промінь зонда втрачає в інстансі, розсіюється далі й тонується за albedo | `GeometryInstance3D.raytracing_scattering` | Vulkan, D3D12 + ray query |
| **L1b–L1e** | **Стабільність і точність екранних зондів**: зонди в центрах тайлів (опційний джитер), плавне згасання на далекій землі, опромінення, узгоджене із сітками DDGI, опційне повторне використання попереднього кадру | `rendering/global_illumination/ddgi/screen_probes_jitter`, `screen_probes_reuse_frame` | Vulkan, D3D12 + ray query |
| **E19b** | **DLSS зберігає свій контекст**, коли змінюється лише масштаб 3D: без кадрів прогрівання, історія зберігається | — | як E2 |
| **GB4** | **Матеріальний попередній прохід**: `fragment()` виконується один раз у попередньому проході глибини, прохід кольору лише освітлює піксель | `render_mode material_prepass` | Forward+ |
| **E16b** | **Консервативна глибина** для шейдерів, які лише відсувають `DEPTH` від камери | `render_mode depth_farther` | Forward+ |
| **AU1** | **Звук на відкритому повітрі**: поглинання повітрям за ISO 9613-1, затримка поширення, безкоштовний фільтр нижніх частот для кожного голосу | `AudioStreamPlayer3D.air_absorption`, `propagation_delay`, `lowpass_cutoff_hz`, `AudioServer.set_air_conditions` | усі |
| **AU1b** | **Одна смуга параметричного еквалайзера на голос** (провал від землі тощо) | `AudioStreamPlayer3D.peak_eq_hz/_db/_q` | усі |
| **AU2** | **WASAPI без пропусків звуку**: запитана вихідна затримка застосовується, аудіопотік працює як MMCSS "Pro Audio" | `audio/driver/output_latency` | Windows |
| **AU3** | **Реверберація**: точний час згасання та згасання високих частот; виправлено посили на реверберацію областей | `AudioEffectReverb.decay_time`, `decay_hf_ratio`, `decay_hf_reference` | усі |
| **AU4** | **Згорткова реверберація** з виміряною імпульсною характеристикою (до 12 с) | `AudioEffectConvolution` | усі |
| **fixes** | Маски стадій бар'єрів асинхронних обчислень E6 (`0013`); 3D-шейдери Compatibility не компілювалися (`0033`); матеріал, чия `Texture2DRD` втратила свою RD-текстуру, переставав малюватися (`0038`); проходи глибини та unshaded у Mobile не компілювалися з увімкненим `micro_shadowing` (`0046`); назви бекендів FFX 3 копіювалися через `wcsncpy` без термінатора, виходи sheen та iridescence у VisualShader та текстовому редакторі шейдерів (`0047`); взаємне блокування під час запуску між компіляцією варіантів шейдерів і конвеєрів, стандартна помилка (`0048`); м'які спрямовані тіні (PCSS): ореол навколо тонких об'єктів, відсутність контактного ущільнення, подвоєний розмір джерела світла, самозатінення нахилених приймачів у ядрі; неініціалізований макет `EditorDock`, усе це стандартні помилки (`0051`); тести збираються на Windows (макроси `near` / `far`, `0072`); збірка D3D12 зупиняється на Mesa NIR без трасування променів, виконуваний файл перелінковується, коли змінюються бібліотеки NIR (`0075`, `0077`); генерація кадрів FSR 3 на D3D12 через кілька секунд призводила до видалення пристрою (`0079`); версія кешу шейдерів 5 після E5d (`0080`); синглтон редактора не запитується під час запусків із командного рядка, стандартна помилка (`0097`); D3D12: повідомлення debug layer у лозі з `--gpu-validation` (`0100`), бар'єр, стадії якого не відповідають його доступу, зберігає доступ, а не стає COMMON (`0102`); програмний растеризатор: злиття тіней та очищення на D3D12 (`0099`, `0101`, `0103`), у частинок не запитується, чи вони растеризуються програмно (`0104`), окремий буфер прямокутників для кожного в'юпорта (`0105`); `surface_tool.cpp` збирається без SCU (`0105`) | — | — |
| **core** | Ідентифікація форку: тег можливості `mariner` у кожній збірці, назва збірки за замовчуванням `mariner` | `OS.has_feature("mariner")` | усі |
| **tests** | doctest-покриття всього вищезазначеного, `tests/mariner/test_mariner_*.cpp`, тег `[Mariner]` | `scons tests=yes` | — |

Зображення (`docs/shots/`, по одному на патч, кілька панелей у кожному) — це кадри наскрізних сцен, відрендерені на
RTX 2070 Max-Q з Vulkan скриптом `mariner/tests/run_e2e.ps1 -Shots` та зібрані докупи
`mariner/tests/shots/compose.py` (прогін 18.11.2026, `0104`: 69 із 71 сцени успішні, решту дві виправлено в `0105`). Номери патчів тут — серії 4.8; картинки зберегли номери серії 4.7.2.

Докладний опис кожного пункту (дизайн, обмеження, приклади на GDScript, чек-листи ручного тестування) міститься в
`mariner/README.md` (російською), журнал прогонів на ПК — в `mariner/docs/pc_checks.md`.
Наскрізні сцени для lavapipe або реального GPU лежать у `mariner/tests/<group>/` (`run_e2e.ps1` запускає їх усі,
на Vulkan або D3D12).

### Коротко про API

**DLSS та генерація кадрів (E2, E3)**

```gdscript
var sl = Engine.get_singleton("Streamline") if Engine.has_singleton("Streamline") else null
if sl and sl.get_capability(0):                   # STREAMLINE_CAPABILITY_DLSS
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_DLSS
	get_viewport().scaling_3d_scale = 0.66        # 1.0 DLAA, 0.66 Quality, 0.58 Balanced, 0.5 Perf, 0.33 Ultra Perf
	if sl.get_capability(1):                      # STREAMLINE_CAPABILITY_DLSS_G
		get_viewport().set("frame_generation", true)
		sl.set_parameter(4, 3)                    # STREAMLINE_PARAM_DLSS_G_FRAMES: 4x (2x на RTX 40)
```

Якщо вибрано DLSS, але він недоступний, рушій записує попередження в лог і переходить на білінійне масштабування. Генерація
кадрів працює лише разом із DLSS/DLAA і лише в SDR: DLSS-G не підтримує ланцюжок обміну FP16 HDR.

**Трасування променів у CompositorEffect (E5a)**

У `_render_callback` `RenderSceneBuffersRD` надає `has_raytracing_scene()`, `get_raytracing_tlas()`,
`get_raytracing_instance_buffer()` (128 байтів на інстанс), `get_raytracing_material_buffer()` (96 байтів на
інстанс), `get_raytracing_instance_count()`, `get_raytracing_texture_uniform_set(shader, set)` та
`get_raytracing_textures()`. Маска променя: біти 0–6 — це шари 1–7, біт 7 — шари 8–20. Прозорі поверхні не
додаються в TLAS. Код ShaderMaterial на влучаннях не виконується: параметри матеріалу читаються за назвою (`albedo`,
`roughness`, `metallic`, `emission`, `texture_albedo`).

**Асинхронні обчислення (E6)**

```gdscript
var rd := RenderingServer.get_rendering_device()
var async: bool = rd.call("async_compute_begin")   # true: робота йде в другу чергу
var cl := rd.compute_list_begin()
# ... ресурси, створені з *_ASYNC_COMPUTE_BIT
rd.compute_list_end()
rd.call("async_compute_end")
```

Правило: усе, що основна черга читає в кадрі N, друга черга мала записати в кадрі N−1, тому використовуйте
подвійну буферизацію. `async_compute_get_info()` показує, що пішло в другу чергу та чому щось повернулося до
основної.

**Другий GPU (E8)**

```gdscript
# у робочому потоці, а не в головному
for d in RenderingServer.call("get_physical_devices"):
	print(d.index, " ", d.name, " ", d.type_name, " uma=", d.uma, " main=", d.is_main)
var rd: RenderingDevice = RenderingServer.call("create_local_rendering_device_on", 1)
# ... compute_list_* ; rd.submit(); rd.sync(); rd.buffer_get_data(buf); rd.free()
```

Дані передаються на основний GPU через системну RAM, тому тримайте результати невеликими: поля та спектри, а не кадри. Ray query та
mesh-шейдери вмикаються на локальному пристрої лише тоді, коли цей пристрій їх підтримує. Локальні пристрої не отримують другу
чергу з E6.

**Освітлення та зображення (E12, E18, F1, F3)**

```gdscript
var env: Environment = $WorldEnvironment.environment
env.set("ddgi_enabled", true)             # Vulkan / D3D12 + ray query; інакше ігнорується
env.ssao_enabled = true
env.set("ssao_gtao", true)                # E18
env.set("ssao_gtao_thickness", 0.5)       # F1, метри; 0 = GTAO на основі горизонту
env.set("color_grading_enabled", true)    # F3, Forward+
env.set("color_grading_temperature", 5600.0)
env.set("color_grading_shadows", Color(0.9, 0.95, 1.1))
```

**Статична геометрія під керуванням GPU (E25)**

```gdscript
for mi in get_tree().get_nodes_in_group("static_props"):
	mi.set("gpu_static", true)            # лише відповідні MeshInstance3D; інші лишаються на звичайному шляху
print(RenderingServer.call("scenario_get_gpu_static_info", get_world_3d().scenario))
```

**Віртуальна геометрія (V1–V5)**

```gdscript
# Кластерний LOD: один раз на меш (зберігається разом з ним); MeshInstance3D з ним малює розріз, вибраний на GPU.
rock_mesh.call("build_cluster_lod")
# Камені: непрямий MultiMesh, дрібні інстанси растеризуються обчислювальним шейдером, затінюються матеріалом visibility_resolve
# (шейдер: render_mode visibility_resolve; усе у fragment()).
RenderingServer.multimesh_allocate_data(mm, count, RenderingServer.MULTIMESH_TRANSFORM_3D, true, false, true)
RenderingServer.call("multimesh_set_indirect_view_culling", mm, true)    # розподіл за розміром на екрані (V5-T3)
RenderingServer.call("multimesh_set_indirect_shadow_culling", mm, true)  # також у тінях від сонця (V5a)
RenderingServer.call("multimesh_set_software_raster", mm, true)
```

---

## Збірка

Спеціальні прапорці не потрібні: будь-яка збірка цього репозиторію містить усі розширення та ідентифікує себе як
форк.

### Windows (MSVC)

Вимоги: Git, Python 3 з `pip install scons`, Visual Studio 2022 Build Tools (C++).

```bat
scons platform=windows target=editor production=yes d3d12=yes vulkan=yes
scons platform=windows target=template_release production=yes d3d12=yes vulkan=yes
```

`mariner/build_windows.bat` (збирає форк, у якому лежить) робить усе це:
- перевіряє інструменти;
- встановлює залежності D3D12 (Mesa NIR, Agility SDK);
- завантажує Streamline (`fetch_streamline.py`, з перевіркою SHA-256);
- вмикає Aftermath, якщо SDK розміщено в `mariner/deps/` (`fetch_aftermath.py`);
- збирає редактор і шаблони.

`build_windows.bat editor` збирає лише редактор. `build_windows.bat tests` збирає з тестами та запускає їх.

| Параметр SCons | за замовчуванням | що |
|---|---|---|
| `use_streamline` | `yes` | DLSS, DLSS-G, Reflex, PCL; поза Windows вимикається сам |
| `use_aftermath` | `no` | Nsight Aftermath. Потребує заголовків SDK у `thirdparty/aftermath/include`; без них збірка триває без Aftermath і виводить попередження |

### Linux → Windows (MinGW)

```sh
scons platform=windows use_mingw=yes target=editor d3d12=yes vulkan=yes production=yes lto=none
```

Очікується, що Mesa NIR для gcc лежить у `bin/build_deps/mesa-x86_64-gcc`. Ця збірка повільніша, не має Agility SDK і
призначена для перевірки змін.

### DLL поряд із виконуваним файлом

Без цих DLL рушій працює як стандартний Godot, а можливості DLSS повідомляють `false`.

* **Streamline 2.10.0** (production DLL з `bin/x64/`
  [релізу SDK](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0)):
  `sl.interposer.dll`, `sl.common.dll`, `sl.dlss.dll`, `nvngx_dlss.dll`. Для E3 також потрібні `sl.dlss_g.dll`,
  `nvngx_dlssg.dll`, `sl.reflex.dll`, `sl.pcl.dll` та `NvLowLatencyVk.dll`. Експорт Godot їх не копіює: під час
  експорту гри покладіть їх поряд із виконуваним файлом вручну, разом із `streamline.license.txt`,
  `nvngx_dlss.license.txt` та `reflex.license.txt`.
* **Aftermath**: `GFSDK_Aftermath_Lib.x64.dll`. Потрібна лише для `--debug-shaders`.

## Тести

```sh
scons platform=<...> target=editor tests=yes
godot --test --headless --test-case="*Mariner*"
```

Тести охоплюють:
- мову шейдерів та компілятор (E1, E4, E7, E16);
- переліки, властивості та їхні значення за замовчуванням, налаштування проєкту, прив'язки ClassDB;
- шлях «Streamline недоступний»;
- ідентифікацію форку;
- там, де доступний Vulkan (включно з програмним lavapipe): створення пристроїв і ресурсів для E6–E8 та список
  фізичних пристроїв;
- макети даних та обчислення на боці CPU для можливостей рендерингу (E10–E25, F1, F3, M1, M2), наприклад матрицю балансу білого.

Саме зображення перевіряється наскрізними сценами (`mariner/tests/`), а не doctest.

На звичайні збірки тести не впливають.

`mariner/test_patches.sh [--repo <clone>] [--binary <godot built with tests=yes>]` перевіряє
серію патчів у `mariner/patches/`:
- патчі чисто накладаються на `4.8-stable`;
- результат збігається з деревом цього форку;
- `git diff --check`, clang-format на змінених рядках і тести проходять.

## Сторонній код

| | джерело | ліцензія |
|---|---|---|
| `thirdparty/streamline/` | NVIDIA Streamline SDK 2.10.0 (заголовки) | MIT; DLSS / DLSS-G / Reflex: ліцензії NVIDIA на розповсюдження |
| `drivers/streamline/` | перенесено з NVIDIA-RTX/godot, плюс наші зміни (HUD-less, MFG, PCL) | MIT |
| `drivers/aftermath/` | перенесено з NVIDIA-RTX/godot; Aftermath SDK не входить до репозиторію | MIT (код), ліцензія NVIDIA (SDK) |
| `servers/rendering/renderer_rd/shaders/raytracing/`, `render_raytracing*`, `render_pathtracer*` | перенесено з NVIDIA-RTX/godot, перероблено під inline ray query | MIT |
| `shaders/effects/gtao.glsl` (E18), `shaders/effects/tonemap_gt7_inc.glsl` (E23) | перенесено зі [Spartan Engine](https://github.com/PanosK92/SpartanEngine), лише з MIT-знімка `cb258a150` (пізніші коміти під ліцензією, відмінною від MIT) | MIT |
| `shaders/effects/cas.glsl` (E23) | AMD FidelityFX CAS у тому вигляді, в якому його використовує Spartan Engine | MIT |
| `thirdparty/amd-fsr3/` (E24) | AMD FidelityFX SDK 1.1.4: FSR 3.1 та генерація кадрів, з 2 невеликими патчами | MIT |
| Трасування променів на D3D12 (E5d) | на основі upstream Godot PR #118654 | MIT |
| mesh-шейдери на D3D12 (E7b) | SPIRV-Cross (`thirdparty/spirv-cross` з Godot); DXC (`dxcompiler.dll`, `dxil.dll`) завантажується `install_d3d12_sdk_windows.py`, не входить до репозиторію | Apache 2.0; DXC: LLVM / NCSA |
| DAG кластерів (V1), маски з полем відстаней (AA2) | meshoptimizer та msdfgen, уже наявні в `thirdparty/` Godot | MIT |

Усе інше (E9–E25, F, G, M, AA, GB, L, V, AU) — наш власний код, написаний за опублікованими статтями (програмний
растеризатор — за Laine and Karras 2011 та Nanite 2021). Ідеї з інших рушіїв
(CryEngine, X-Ray, Filament, Spartan після `cb258a150`) використано без копіювання коду. `COPYRIGHT.txt` перелічує всі
сторонні файли.

## Відомі обмеження

* DLSS Ray Reconstruction не перенесено.
* Mesh-шейдерам на D3D12 потрібні `dxcompiler.dll` та `dxil.dll` поряд із виконуваним файлом (збірка кладе їх у `bin`).
* DLSS-G потребує RTX 40/50, свіжого драйвера та апаратно прискореного планування GPU (HAGS). Не працює з
  HDR (ланцюжок обміну FP16). В'юпорти, які самостійно виводяться на екран поверх основного, DLSS-G
  вважає інтерфейсом.
* На D3D12 зі Streamline пристрій створюється через `sl.interposer.dll`, і Agility SDK тоді не використовується.
* Багатопотоковий рендеринг (`thread_model = Multi-Threaded`) зі Streamline не тестувався.
* Статичні GPU-батчі (E25) не відсікаються на GPU для тіней точкових джерел у режимі dual-paraboloid та для XR; там вони
  малюються повністю. Діапазони видимості зі згасанням та `visibility_parent` залишають інстанс на звичайному шляху.
* Генерації кадрів FSR 3 потрібен V-Sync.
* Нові вбудовані змінні фрагментного шейдера `SHEEN*` та `IRIDESCENCE*` приймаються Compatibility, але там не мають ефекту.
* Кластерний LOD (V2–V4) — для окремих `MeshInstance3D` (не MultiMesh і не скіновані); MultiMesh зберігає дискретні LOD.
  Потокове завантаження тримає копію індексів на CPU.
* Програмний растеризатор (V5) використовує першу поверхню меша, не більше 127 таких MultiMesh на кадр; у його
  матеріалі `vertex()` не виконується. Тіні spot та omni малюють такі інстанси як меші. Поки що він не швидший за
  меші: інстанси в ньому не мають LOD.
* Кольорокорекція (F3), ефекти об'єктива, розмиття в русі, контактні тіні, DDGI, ReSTIR та статичні GPU-батчі — лише
  Forward+.
* Залежні від GPU частини перевіряються збіркою, doctest, наскрізними сценами на lavapipe та в грі на ПК з
  GPU NVIDIA RTX. AMD та Intel, зокрема інтегровані GPU як другий GPU (E8), майже не тестувалися.

## Гілки та оновлення

* `master` — робоча гілка: дерево 4.8-stable з усіма змінами Mariner (до 17.12.2026 — 4.7.2-stable; те дерево
  збережено в гілці `4.7.2`). Форк — окремий репозиторій; гра
  ([mariner-simulator](https://github.com/shibisty/mariner-simulator)) використовує редактор, зібраний
  `mariner/build_windows.bat` (`mariner/bin/`).
* Ті самі зміни, по одному патчу на завдання, зберігаються в `mariner/patches/` (`git am` поверх `4.8-stable`; останній
  патч, «port to Godot 4.8», — те, чого потребував перехід з 4.7.2 понад накладання серії).
  `mariner/test_patches.sh` перевіряє, що серія дає точно дерево цього форку, за винятком README,
  `docs/shots/` та `mariner/`. У форку немає upstream-тегів; отримайте базу один раз командою
  `git fetch --no-tags https://github.com/godotengine/godot.git tag 4.8-stable`.
* Перехід на нову версію Godot: накладіть серію патчів на новий тег, розв'яжіть конфлікти, перенесіть результат у
  `master`, потім запустіть `--test-case="*Mariner*"` та `test_patches.sh`.

## Підтримка

Якщо цей проєкт вам допомагає, ви можете підтримати його розробку на Patreon ❤️

[![Patreon](https://c5.patreon.com/external/logo/become_a_patron_button.png)](https://www.patreon.com/cw/shibisty)
