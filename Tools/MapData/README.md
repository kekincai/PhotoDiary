# 自绘地图的海岸线

`PhotoDiary/Resources/Map/coast.bin` 由 `make-coast.py` 从 Natural Earth 的 1:10m 陆地和湖泊生成：切成八级方块，每级按自己的精度抽稀，坐标量化后压缩，不到 2 MB。格式写在脚本开头，读它的是 `CoastAtlas.swift`，画它的是 `CoastView.swift` 和 `Coast.metal`。

Natural Earth 是公有领域，不要求署名。原始文件有 15 MB、随时能重新下载，不进版本库（`source/`）：

```
mkdir -p Tools/MapData/source && cd Tools/MapData/source
base=https://raw.githubusercontent.com/nvkelso/natural-earth-vector/ca96624a56bd078437bca8184e78163e5039ad19/geojson
curl -fO $base/ne_10m_land.geojson    # 1ac90796408bc6ad6911d69448485d3c4dbf2190370080368a09976e1c9f7416
curl -fO $base/ne_10m_lakes.geojson   # 2d036f53dedec578001c5c30c2959ee7d4eebc1306900fa4367c49929ec8f2d9
```

（后面是 SHA-256。）核对过再生成，在仓库根目录：

```
python3 -I Tools/MapData/make-coast.py Tools/MapData/source/ne_10m_land.geojson Tools/MapData/source/ne_10m_lakes.geojson PhotoDiary/Resources/Map/coast.bin
```
