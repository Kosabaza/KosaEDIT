# KosaEdit 0.3.0

Zmiany z 12 października 2026:

1. Zwijanie i rozwijanie pojedynczych paneli z lokalnym zapamiętywaniem. Focus timeline i Cmd+Shift+F pozostawiają sam timeline; Full screen timeline dodatkowo włącza pełny ekran macOS.
2. Import MXF, metadane timecode i jawne ustawianie pozycji według TC pliku. Dla zgodnych rodzin czasu część klatki jest przeliczana na klatkaż projektu, np. 50 fps NDF → 25 fps. Niezgodne rodziny/DF wymagają właściwej zgodności albo pozycji ręcznej. Proxy ProRes jest nowym plikiem tworzonym przez dołączony FFmpeg; źródło pozostaje bez zmian.
3. Whole setlist układa utwory poziomo, po sobie w kolejności setlisty, na wspólnych ścieżkach. Oś jest projekcją wizualną: absolutne timecode każdego utworu, seek i zapis projektu pozostają zachowane.
4. Follow korzysta z natywnego przewijania przy odświeżaniu 60 Hz, z krótką pauzą po ręcznym przewijaniu. Interpolacja dotyczy widoku; nie zmienia zegara ani komend do ATEM-a.
5. Okno edycji markerów: wybór utworu/markera, nazwa, TC, zapis, usuwanie i przejście do pozycji. Markery są publikowane operatorom; widoczne są bieżący, następny i lista utworu.
6. Większy, regulowany timecode i większe etykiety kamer, M/E, Program/Preview/AUX oraz opisów w widoku operatora. Faktyczne trasy z miksera są odróżnione od planowanych ujęć.
7. Dodatkowe okno Director z niezależnym wyborem ścieżek kamer/wyjść, zakresu, zoomu i wysokości wierszy. Wspólny projekt i sterowanie; prezentacja nie przestawia edytora.
8. Panel Network server: start/stop HTTP i OSC, osobne wskaźniki, status Starting/Running/Failed oraz link operatora. Running wymaga gotowości obu nasłuchów.
9. Capture przez DeckLink lub AVFoundation: kamera laptopa, Continuity Camera i zgodne USB/UVC udostępnione macOS. Wymagane właściwe uprawnienia/sterowniki; nie jest to obsługa każdego własnościowego SDK.
10. Rozszerzone HTTP API dla tras kamer, wyboru utworów, seek, markerów oraz jawnego REC/LTC start/stop. Uwierzytelnianie Bearer, endpoint capabilities, walidowane odpowiedzi i instrukcje Companion PL/EN wraz z przykładami JSON. Operator sieciowy z większym TC i markerami.
11. Odczyt LTC niezależnie od synchronizacji zegara. Przy udzielonej zgodzie na mikrofon monitor startuje po uruchomieniu aplikacji. Enable monitor prosi o zgodę; Follow LTC przełącza zegar. Stop following rozbraja i pozostawia odczyt incoming TC.

Próbka Sony `961_0004.MXF`: 50 fps NDF, TC 01:09:07:00; AVFoundation nie odtwarzał oryginału. Mapowanie TC na 25 fps daje 103675 klatek, a Source In 2 s daje 103725. Wynik jednej próbki nie potwierdza wszystkich trybów FX6. Proxy całego pliku może być duży i wymaga miejsca na dysku.

Manuale PL/EN rozszerzono o MXF/proxy, markery, realizatora i nowe sterowanie sieciowe. Osobne instrukcje Companion otwiera menu Documentation. Format projektu pozostaje zgodny ze starszymi linkami videoPath; nowe metadane/proxy są opcjonalne. Starsza aplikacja może nie zachować nowych pól po ponownym zapisie.

Testy kodu i podglądu nie stanowią odbioru fizycznego ATEM/LTC/capture, opóźnień LAN ani dokładności jednej klatki. PTZ, inne marki mikserów i współpraca online pozostają kolejnymi etapami rozwoju.
