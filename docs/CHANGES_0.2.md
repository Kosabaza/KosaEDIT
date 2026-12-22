# KosaEdit 0.2.0

Zmiany z 12 października 2026:

1. Przenoszenie paneli przez wybór lewo/prawo/dół/ukryty, dzielniki do zmiany rozmiarów i presety edycji/operatora. Układ i szerokości zapisują się na Macu; wysokości wewnętrznych podziałów nie są częścią projektu.
2. Usuwanie kamer z kontrolą użycia we wszystkich utworach i trasach, również w wyłączonych ujęciach. Przypisanie do innej kamery lub usunięcie ujęć jest jedną operacją Undo.
3. Minimalizacja z przycisku na pasku, menu Workspace i Cmd+M. Zegar i automatyka działają dalej.
4. Panel LTC zawiera przycisk start/stop, stan, poziom i ostatni odebrany adres LTC. Jest on odrębny od zegara realizacji, który może kontynuować przez holdover.
5. Podwiersze kamera+trasa pozwalają oglądać tę samą kamerę jednocześnie na Program, Preview i AUX.
6. Przeciąganie ujęć i prawego uchwytu długości pokazuje wynik przed zatwierdzeniem. Magnes ma próg 8 pikseli, a kolizje blokują tę samą trasę, także między różnymi kamerami. Edycja liczbowa i duplikowanie również chronią przed nowymi kolizjami.
7. Przeciąganie markerów na własnym pasku, z ograniczeniem do zakresu utworu. Linijkę można przeciągać do przewijania zegara.
8. Oddzielny panel statusu miksera z trybem próby/live, łączeniem, modelem, hostem i stanem Program/Preview/AUX.
9. Linkowany plik wideo, jeden zakres na utwór: Source In/Out i pozycja timecode. Wspólny plik można przypisać innym utworom. Odtwarzanie śledzi zegar i jest początkowo wyciszone.
10. Wybór karty audio i kanału zarówno w głównym panelu, jak i ustawieniach. Zmiana wymaga zatrzymania LTC; kanał jest ograniczany do możliwości wybranej karty.
11. Cała setlista w widokach timeline i listy ujęć, z prawdziwymi adresami TC. Utwory o powtarzającym się TC mają osobne grupy; sposób automatycznego wyboru utworów pozostaje ustawieniem projektu.

Dokumentacja i manual PL/EN: `output/pdf/KosaEdit-Manual-PL.pdf` oraz `KosaEdit-Manual-EN.pdf`, po 10 stron. Projekt nadal używa schematu 1 i odczytuje starsze pola `videoPath`; nowe dane mediów są opcjonalne. Zapis takiego projektu w starszej aplikacji może nie zachować nowych zakresów.

Zmiana skrótu: dodawanie markera przeniesiono z Cmd+M na Cmd+Shift+M, aby Cmd+M służyło minimalizacji.

Kolejne proponowane ulepszenia: osobne tokeny podglądu i sterowania, eksport historii realizacji, raport kalibracji offsetu oraz zapisywane mapowania MIDI. Bezpośrednie testy ATEM, fizycznego LTC i UltraStudio pozostają wymagane przed użyciem na realizacji.
