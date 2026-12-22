# KosaEdit 0.12.1 (38) — wyrównanie Program/Preview podczas zoomu

Data: 20 października 2026. Poprzednia wersja: 0.12.0 (37).

## Wynik i poprawka

**PASS: 55 zestawów regresyjnych i 460 testów SwiftPM w 58 zestawach.** Pakiet arm64/macOS 14+ `build/KosaEdit.app` zbudowano i zweryfikowano przez `codesign --verify --deep --strict`. Potwierdzono zgodność 533 plików wejściowych. Poprzednia wersja pozostaje w `build/KosaEdit.previous.app`.

Przy dużym przybliżeniu szerokość długiego ShotBlock przekraczała renderowany fragment timeline. Zewnętrzna ramka toru używała domyślnego centrowania, dlatego różne maksymalne szerokości ujęć przesuwały Program i Preview o różne wartości. W `CameraTimelineView.laneView` dodano jawne wyrównanie `.leading` do ograniczonej ramki toru. Wszystkie wyjścia korzystają z tej samej osi czasu. Nie zmieniano zapisanych czasów, formatu projektu ani poleceń miksera.

## Potwierdzenie natywną regresją

Przed poprawką odtworzono błędne pozycje natywnych uchwytów przy 25 i 70 px/s. Pierwszy szkic fixture miał dodatkowo fazę 220 px/s, przekraczającą limit aplikacji 160 px/s; nie użyto tej fazy jako dowodu błędu, a końcowy test używa poprawnego maksimum. Po poprawce test sprawdza rzeczywiste uchwyty i korpusy ujęć w NSHostingView dla Program/Preview/AUX o różnych długich odcinkach, powiększanie i pomniejszanie oraz przewinięty fragment. Pozycje są porównywane z dokumentową osią timecodu; kontrola obejmuje także brak mutacji projektu i transportu. Zmiany zoomu wprowadzane są do rzeczywistego widoku przez jego konfigurację; nie jest to fizyczny test każdego przycisku zoom.

Pełny zestaw gestów myszy i geometrii: **471 kontroli, 0 błędów**, w tym 155 nowych kontroli wyrównania w 14 fazach. Sprawdzono oba układy timeline i oba zakresy utworów. Przy 25 px/s wspólny początek Program/Preview/AUX zmienił się z błędnych −232/−1482/−857 px na oczekiwane 250/250/250 px. Dowody zapisano w `zoom-alignment-audit.json` i logach `focused-zoom-*.log`. Pozostałe wcześniejsze testy klawiatury, przewijania, wielokrotnego zaznaczenia, opisu ujęć, mediów, API i Companion również przeszły pełną bramkę.

## Wydajność

```text
Clock 25k shots 5ms lateness count=452 p50=0.000 ms p95=0.893 ms max=12.731 ms
Clock update interval count=67 p50=34.984 ms p95=35.765 ms max=39.812 ms
Conductor publish 1000 songs/40000 shots median_ms=0.0009849169291555882 samples=[0.001193249598145485, 0.0008333334699273109, 0.0009849169291555882, 0.0008584167808294296, 0.0009979167953133583]
TIMELINE BENCHMARK mode=final shots=20000 cuts=80 cutRoots=0 cutWallMs=1251.880 resizeSteps=160 resizeRoots=0 resizeWallMs=8723.789 httpCount=1294 httpP95Ms=2.007 httpMaxMs=7.968 httpErrors=0 stateAgeP95Ms=219.887 stateAgeMaxMs=287.746 publicationGapMaxMs=287.661
```

Pomiary pochodzą z zestawów testowych na tej maszynie. Nie deklarują FPS ani fizycznego opóźnienia miksera. Używano prywatnych materiałów, inertnych adapterów i loopback. Produkcyjnej aplikacji ani fizycznego ATEM/LTC/audio/capture nie uruchamiano.

## Publikacje i dowody

Dokumentacja PL/EN liczy sześć PDF i 299 stron; przeszła 564 kontrole bez błędów. Zawartość pakietu obejmuje 25 zweryfikowanych zasobów, w tym PDF, lokalizacje, ikonę i Companion 0.4.1. Schemat 1, API 0.7 i Feedback 1 pozostają zgodne; moduł Companion nie wymaga nowej wersji.

- `docs/qa/2026-10-20-v0.12.1/validation-summary.json`: lista 55 zestawów i metryki.
- `release-tests.log`: SHA256 `10edfd33967da817a522ac5c543fa828d134e730e098a87d3dcf66656d3f7568`.
- `release-validation.json`: SHA256 `ee644d365977d50621921d797e93235bb2faf982280e1ac6a7cbeb8f1d5a393d`.
- `package-verification.json`, `package-build.log`: kontrola gotowego pakietu.
- `documentation/documentation-source-freeze.json`: publikacje i źródła dokumentacji.

## English summary

KosaEdit 0.12.1 (38) fixes lane-dependent horizontal shifts while zooming. Long shot content could exceed its virtualized slice and be centered by the lane frame; explicit leading alignment keeps Program, Preview and AUX on the shared time axis. Native coordinate checks reproduce the failure before the fix and cover repeated zoom changes and scrolling after it. All 55 regression wrappers and 460 SwiftPM tests passed; the ad-hoc signed package and bundled resources were verified. No production application or physical show hardware was operated.
