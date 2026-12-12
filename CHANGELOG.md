# Changelog

## 0.2.1

- Added a 3200–9000 K sunlight control. The same daylight color feeds surfaces, stained glass, clouds, reflections and shafts. The default 6000 K keeps the previous daylight source.
- Added Classic, Natural, Cinematic, Warm Film and Cool styles with adjustable strength. Natural is the new default. Classic restores the 0.2.0 grade.
- Added midtone contrast, shadow detail and highlight compression. The new controls stay independent of the four quality presets.
- The eight menus now cover 59 settings. The pack builder also checks localized names for all style and diagnostic selections.

## 0.2.0

- First public release under GPL-2.0-only.
- 53 settings across eight menus, with English and Simplified Chinese labels and tooltips.
- Four quality presets, from Performance to Ultra. High carries forward the 0.1.16 defaults.
- Independent tuning for air and underwater light shafts, foliage motion, water optics, night ambient light, shadows, reflections, exposure and color.
- Includes the preview series’ fixes for colored-glass interfaces, player depth, rain cover and underwater transitions.

## 0.1.16

- 彩色玻璃使用实际绘制的前表面透色，轮廓在移动时保持稳定。同色玻璃相接时只滤色一次，隔开的玻璃和不同颜色的玻璃仍然分层透色。
- 第三人称角色和皮肤外层按自身深度合成，仰视时也能完整显示在天空前。

## 0.1.15

- 收敛草地和绿色植被的饱和度与亮度。恢复生物受伤时的红闪。
- 平滑水下天空光和曝光的变化。浅水入口暂时探测不到水面时，从实际下潜距离接续。超出探测范围前，推算得到的水面逐渐淡出。
- 色玻璃块和玻璃板逐层过滤太阳光、手持灯和放置光源。反射复用场景的局部光照，普通透明玻璃保持近乎无色，遮光玻璃挡光。
- 密集光源保留颜色贡献并共用分组可见度估算。积水按垂直方向检查屋顶、玻璃、树冠和水，玻璃板与薄方块按实际形状判断覆盖。

## 0.1.14

- 入水与出水使用连续过渡。水下环境光、物体受光和光束随垂直深度衰减，水面超出探测范围时沿上一帧记录的深度继续计算。
- 普通火焰从暖橙边缘过渡到淡金色火芯。叶底减弱过强的透光和天空反光。甘蔗、竹子和竹笋固定在原位。
- 画面使用略冷的阴影与微暖的高光，亮部过渡更柔和。

## 0.1.13

- 草叶和小型植被在模型的原始位置采光，软化同一株植被内部的近距离阴影。每株植物的摆动相位和节奏不同，高草和双层花卉的上下半部同步弯曲。
- 轻微增强林间光束和水下丁达尔效应。树冠内部的近距离自阴影过渡更柔和。
- 从水面上看水底时，透射率随水中光路长度略微降低。浅水仍能看清水底。

## 0.1.12

- 太阳阴影恢复按投影深度估算遮挡和软边，减少风动树冠下树皮和地面的逐帧跳变。
- 体积光继续使用叶片覆盖率。实体遮挡标记单独存放，极低覆盖率量化后仍能平滑透光。

## 0.1.11

- 风动树冠的底面保持平面。画面和阴影图使用同一张叶片覆盖图，向上看时也使用叶面深度。近距离叶片自遮挡按间距平滑，树干和墙面的投影仍使用原有接触阴影。
- 林下体积光沿视线逐段积分，结合高度、阴影可见度和透射率。叶片与屋檐边缘用当前像素的视线补算，减少半分辨率光束跨到前景上。
- Voxy 远景的不透明地形使用独立的 32 位线性深度，和水面分别合成。远坡和远水上的单像素横纹使用受深度约束的抗锯齿。

体积光的实现参考 [Noble 的空气散射](https://github.com/BelmuTM/Noble/blob/master/shaders/include/atmospherics/fog_air.glsl) 和 [MakeUp Ultra Fast 的阴影采样](https://github.com/javiergcim/MakeUpUltraFast/blob/master/shaders/lib/volumetric_light.glsl)。远景深度的接口参考 [Photon 的 Voxy 配置](https://github.com/sixthsurge/photon/blob/main/shaders/program/voxy.json)。

## 0.1.10

- 叶片表面、内部叶片和投影共用连续的风动。树影边缘按叶片覆盖率过渡。近景和 Voxy 远景的樱花叶统一保留粉色花瓣，并收敛直射高光。
- 重新检查了原版方块模型。海带、海草、藤蔓、作物等薄片模型使用纹理覆盖率估算手持灯和放置灯的遮挡，压力板、活板门等仍按模型轮廓投影。
- 水面倒影按水面高度和法线合成。贴近地平线时扩大采样覆盖，缓和对岸倒影的横纹。细化了近岸的波形、折射和水色。
- 用方向性抗锯齿保留远景纹理，轻微提高白天画面的饱和度，给火焰和萤石恢复橙金色。太阳、云层、月光倒影和体积光在日出日落时逐渐变化。

## 0.1.9

- 阴影图的采样网格只随镜头位移更新。正常昼夜推进时，太阳转动带来的阴影移动连续，远离世界原点时也保持稳定。
- 阳光掠过方块侧面时，遮挡强度连续过渡，修复砂岩和树皮突然跳亮或变暗的问题。叶片透光、窄缝投影和体积光使用同一套稳定的阴影网格。
- 放置的火把、灯笼、海晶灯等光源按实际位置、颜色和亮度照明，并沿方块模型计算距离衰减和软阴影。室外夜晚使用深蓝色天光。
- 阳光、天空倒影和体积散射遵循实际天光可达性，消除封闭洞穴中沿岩石棱边漏进的亮光。

## 0.1.8

- 间接光改为贴合世界坐标的体素光照探针，消除树皮、石材侧面和顶板底面的环状色斑。曝光随眼部环境光和昼夜缓慢调整。
- 太阳阴影统一从稳定的阴影图采样，接触区保留细节，水下阴影增加平滑过渡。实时光线追踪用于近场倒影和手持灯阴影，手持灯按方块模型形状遮挡。
- 水面高度读取自世界中的水面网格。折射和焦散使用固定水位，水底的阴影固定在几何表面上，近处波纹只对同一面的材质产生轻微折射。
- 空气和水下体积光以多点积分计算，结合接收面的真实深度重建遮挡边缘。远处水面逐渐减弱不稳定的屏幕空间反射细节。

## 0.1.7

- 手持灯、接触阴影和反弹光沿原版方块的状态轮廓追踪。压力板、活板门、半砖、楼梯、围栏等只在轮廓内遮挡光线。未分类的模组方块仍按画面几何投射太阳阴影。
- 间接光使用稳定的多方向采样，减少树皮、砂和石材侧面上随帧滑动的彩纹。阴影的遮挡距离使用双线性采样，近处体素接触阴影只处理实心遮挡。
- 水底的屏幕空间折射在画面边缘和采样失效时逐渐退回原视线。几何深度、材质和水面标签从同一像素读取。
- 远处水面逐渐减弱高频倒影和法线扰动，减少远岸附近的闪动。

## 0.1.6

- 焦散由水面波形的曲率生成，随水深、雨势和阳光遮挡逐渐减弱。从水面上看湖底和潜入水下使用同一套焦散。
- 阴影边缘随遮挡物和受光面的距离变化。接触边缘收紧，树冠投影逐渐变软，叶片和树干分别处理透光。
- 空气和水下体积光按固定距离区间积分，最后一段随地形深度截断。水下保留近期观测的水位，并按折射后的入水位置计算阳光遮挡。
- 倒影按深度和法线限制跨帧混合。间接光的采样相位在同一表面连续变化，石材微法线随纹理尺寸淡出，以减轻移动时的闪动和细碎高光。

## 渲染范围

体素反射覆盖玩家附近，远处倒影依赖画面内的深度。河流与封闭水体按附近的水面网格定位。没有探测到水面的区域使用水下环境散射。水下阳光遮挡沿用太阳阴影图，折射用于阳光的水中传播方向和焦散。
