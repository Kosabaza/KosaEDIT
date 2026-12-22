# KosaEdit 0.12.1 (38) - 2026-10-20

## Polski

Poprawiono rozjeżdżanie się bloków Program, Preview i AUX podczas zmiany powiększenia timeline. Długie ujęcia są wyrównane do wspólnej poziomej osi czasu, także gdy ich szerokość przekracza przygotowany fragment widoku.

| Obszar | W 0.12.0 (37) | W 0.12.1 (38) |
| --- | --- | --- |
| Geometria Program/Preview | Blok szerszy od przygotowanego fragmentu mógł być domyślnie centrowany, dając różne wizualne przesunięcia wierszy. | Jawne wyrównanie do lewej zachowuje wspólne współrzędne początku i końca bloków podczas zoomu. |
| Czasy i sterowanie | Zapisane TC ujęć i trasy projektu. | Bez retimingu, migracji danych ani zmiany tras, zegara czy poleceń miksera. |

### Zakres poprawki
Wiersz kamery renderuje tylko przygotowany fragment timeline, a długi ShotBlock może być od niego szerszy. Domyślne centrowanie zewnętrznej ramki przesuwało taki blok w zależności od jego długości. Jawne wyrównanie do lewej usuwa to dodatkowe przesunięcie. Korekta dotyczy wyświetlania, więc nie trzeba ręcznie przesuwać ujęć ani przeliczać projektu.

Companion 0.4.1, API 0.7 / Feedback 1 i schemat projektu 1 pozostają bez zmian. Wyniki regresji opisuje osobny raport; wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia miksera.

## English

Fixed Program, Preview and AUX blocks drifting apart when zooming the timeline. Long shots retain one horizontal time reference, including blocks wider than the prepared visible slice.

| Area | In 0.12.0 (37) | In 0.12.1 (38) |
| --- | --- | --- |
| Program/Preview geometry | A block wider than its prepared slice could be centered by default, producing different visual row offsets. | Explicit leading alignment preserves common block start/end coordinates during zoom. |
| Timing and control | Saved cue TC and project routes. | No retiming, data migration or change to routes, clock or switcher commands. |

### Scope of the fix
A camera row renders a prepared timeline slice, while a long ShotBlock can be wider than that slice. The outer frame's default centering shifted that block according to its length. Explicit leading alignment removes this additional offset. This is a display correction; shots do not need to be moved manually and project timing does not need conversion.

Companion 0.4.1, API 0.7 / Feedback 1 and project schema 1 remain unchanged. Regression results belong to the separate release report; this patch does not claim new FPS or physical-switcher latency measurements.
