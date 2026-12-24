// 1 where rain or snow can fall around the player, 0 in deserts and other dry biomes. The prepare pass keeps it.
float localWeather() { return texelFetch(colortex7, ivec2(1, 0), 0).a; }
