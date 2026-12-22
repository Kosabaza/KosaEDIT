# KosaEdit 0.8.0 (13)

14 października 2026 / 14 October 2026

## Polski

Wersja rozbudowuje Companion, transport do 8x, edycję ujęć i organizację stanowiska. Wczytanie projektu ma teraz jawne potwierdzenie pliku i jego zawartości, a odsłuch wideo ogranicza częste przewijanie.

1. **Companion 0.2.0 / API 0.5:** dodatkowe akcje J/K/L, szybkości ze znakiem, skoków do ujęć/markerów UUID, aktywnej decyzji o kamerze, odsłuchu i zakończenia capture REC. Nowy feedback i zmienne obejmują tempo/kierunek, ujęcia/markery, decyzje i faktyczne wyciszenie. Dotychczasowe identyfikatory akcji pozostają stałe.
2. **Nazwy kamer z Companion:** mapa ID kamery na tekst/zmienną, np. połączenia ATEM. Jawny SYNC CAM NAMES zmienia nazwy atomowo, z jednym Undo także przy ARM, bez zmiany wejść i timeline. Automatyczne pobieranie raz po connection/reconnect jest opcjonalne i domyślnie wyłączone. Nierozwinięte zmienne odrzucają import.
3. **Płynniejszy odsłuch:** odtwarzacz pracuje ciągle; mały drift koryguje własnym tempem zamiast częstego seek, bez zmiany zegara realizacji. Większe rozbieżności mają rzadsze korekty. Jawne przewinięcie i rzeczywisty skok TC pozostają natychmiastowe; kolejka seek jest ograniczona.
4. **J/K/L w dużym video preview:** kliknięcie obrazu aktywuje własny fokus i podpowiedź. Kontrolki, pola i inne okna zachowują klawiaturę; ten widok nie przejmuje strzałek. Blokady Follow LTC/holdover/REC pozostają, sam monitor LTC jest dozwolony.
5. **Limit 8x:** drabinka J/L to 1, 1,25, 1,5, 2, 3, 4, 6 i 8x. Picker i menu także udostępniają 0,25-8x; chwilowe korekty zachowują kierunek. Wstecz audio jest wyciszone; przy >2x bez natywnego wsparcia kodeka działa wyciszony podgląd klatek.
6. **Przeciwny klawisz zwalnia:** przy >1x zmniejsza szybkość o jeden stopień w dotychczasowym kierunku, a dopiero przy 1x zmienia kierunek. K pauzuje z zachowaniem ARM; start po K wraca do 1x.
7. **Grupy paneli:** kilka paneli w jednym osobnym oknie, Tabs/Vertical split/Horizontal split, drag and drop do grupy, nazwa, kolejność, rozdzielenie lub zadokowanie. Grupy i geometria są zapisywane z projektem i układem.
8. **Settings właściwe dla panelu:** koło zębate prowadzi od razu do odpowiedniej sekcji, także z osobnych okien i grup. Settings ma boczną nawigację między sekcjami.
9. **Dodawanie ujęć:** New shot, Quick add i Add after selected shot; dwuklik pustej ścieżki ustawia kamerę, wyjście i czas. Placement zachowuje pozycję, znajduje wolną lukę albo zastępuje zakres z przycięciem/podziałem i jednym Undo. Until next cut oraz Keep adding ułatwiają kolejne ujęcia.
10. **Szybka edycja bloku:** dwuklik otwiera Edit shot bez seek. Szkic nie zmienia projektu przed Save; zmieniony projekt lub ujęcie wymaga ponownego otwarcia edytora. Blokada edycji przy ARM pozostaje w mocy.
11. **Autoscroll głowicy:** przytrzymanie przy krawędzi linijki przewija timeline także bez kolejnych ruchów myszy. Zwolnienie przycisku albo odejście od krawędzi kończy przewijanie.
12. **Otwarcie i zapis:** pasek pokazuje plik, liczbę utworów/kamer/ujęć i status oraz szczegóły/Finder. Odczyt i zwykły zapis pracują w tle; Cancel i odrzucenie nieaktualnego wyniku chronią bieżący projekt. Project loaded potwierdza dane i ustawienia; media mogą nadal się przygotowywać. Zapis jest atomowy, a nowsze zmiany powstałe w trakcie pozostają oznaczone jako niezapisane.

Nie zmienia się rozdzielenie danych projektu i mediów, zgód wyjść ani jawnego startu usług po otwarciu. Firmware ATEM, fizyczny generator LTC, odsłuch wybranego urządzenia, Stream Deck i capture wymagają odbioru sprzętowego. Wyniki programowe są opisane oddzielnie w raporcie 0.8.0; ta lista nie potwierdza fizycznej realizacji.

## English

This release expands Companion, 8x transport, shot editing and workstation organization. Project loading now explicitly confirms the file and its contents; reference audio avoids frequent seeking.

1. **Companion 0.2.0 / API 0.5:** new transport, signed speed, cue/marker UUID, camera-choice, reference-audio and capture-stop actions, plus extended feedback/variables. Existing action IDs remain stable.
2. **Camera names from Companion:** map camera IDs to literal text or ATEM-connection variables. Explicit SYNC CAM NAMES applies one atomic Undo edit even while armed, preserving inputs and shots. Once-per-connection/reconnect sync is opt-in, off by default; unresolved variables reject the import.
3. **Smoother audio:** continuous playback corrects small drift through the player's own rate, leaving the show clock unchanged. Larger drift uses less frequent corrective seeks. Explicit seeking and real TC jumps remain immediate, with a bounded seek queue.
4. **J/K/L in large video preview:** clicking the picture activates its keyboard target and hint. Fields, controls and other windows retain keys; the preview does not claim arrows. Follow LTC/holdover/REC locks remain; monitor-only LTC is allowed.
5. **8x limit:** J/L steps are 1, 1.25, 1.5, 2, 3, 4, 6 and 8x. Picker/menu support 0.25-8x and nudges retain direction. Reverse audio is muted; unsupported native fast playback above 2x uses silent frame preview.
6. **Opposite-key deceleration:** above 1x, the opposite key reduces speed one step in the current direction. At 1x it changes direction. K pauses while retaining ARM; playback after K starts at 1x.
7. **Grouped windows:** panels share tabs or vertical/horizontal splits, with drag and drop, names, order and detach/dock controls. Groups and geometry are saved with the project/layout.
8. **Contextual Settings:** each panel's gear opens its own section, including floating/group windows; a sidebar switches sections.
9. **Adding shots:** editor, quick add and add-after actions, plus empty-track double-click with camera/output/time defaults. Placement keeps position, finds a free gap or replaces a range with trim/split and one Undo. Until-next-cut and keep-adding options speed up consecutive shots.
10. **Quick shot editing:** block double-click opens Edit shot without seeking. Drafts commit on Save; a changed project/original shot cannot accept a stale draft. Armed editing locks remain.
11. **Playhead edge autoscroll:** holding at a ruler edge scrolls without repeated mouse movement; release or moving away ends it.
12. **Open/save confirmation:** filename/counts/status, file details and Finder reveal make the loaded project clear. Reads and normal saves run in the background; cancellation and stale-result guards preserve current data. Project loaded confirms show/settings while media may still prepare. Atomic saves retain the unsaved indication for edits made after the saved snapshot.

Project/media separation, output permissions and explicit service startup remain in force. Physical ATEM/LTC, audio-output listening, Stream Deck and capture acceptance remain separate from software verification. Test results are recorded in the 0.8.0 report.
