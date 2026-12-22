# KosaEdit 0.10.1 (34) - 2026-10-18

## Polski

Poprawka usuwa potwierdzone przepełnienie stosu przy przeciąganiu wskaźnika timeline blisko krawędzi widoku, szczególnie na szerokim lub powiększonym timeline. Raporty macOS z 0.9.8 (30) i 0.9.10 (32) zawierały tę samą rekurencyjną ścieżkę; pozostawała ona także w źródle 0.10.0 (33).

- Próbka zegara odświeża teraz wyłącznie obraz: nie może ponownie uruchomić wejścia scrub.
- Obsługa myszy i impulsu timera do przewijania krawędzi jest oddzielona od rysowania; zabezpieczenia blokują zagnieżdżone tick/seek.
- Automatyczne przewijanie przy krawędzi, Follow, scrub i J/K/L pozostają. Zachowano wszystkie siedem narzędzi opisów z 0.10.0.
- Schemat projektu 1 i Companion 0.4.0 / API 0.7 / Feedback 1 pozostają bez zmian. Modułu 0.4.0 nie trzeba importować ponownie.
- Sześć instrukcji/dzienników PDF PL/EN ma aktualny numer wydania i opis poprawki. Szczegóły w `TEST_REPORT_0.10.1.md` oraz zanonimizowanym materiale QA.

Potwierdzona diagnoza dotyczy przeciągania wskaźnika, nie osobno udowodnionej awarii samego kółka myszy. Nie deklarujemy nowych pomiarów FPS ani opóźnienia miksera. Po uruchomieniu poprawionej wersji otwórz zapis lub kopię odzyskiwania, sprawdź pozycję i przećwicz ręczne przewijanie w docelowym projekcie.

## English

This hotfix removes the confirmed stack overflow while dragging the playhead near a timeline viewport edge, particularly on a wide or zoomed timeline. macOS reports from 0.9.8 (30) and 0.9.10 (32) contain the same recursive callback path; the 0.10.0 (33) source retained it too.

- Clock samples now refresh visuals only; they cannot dispatch new scrub input.
- Mouse/timer edge pulses are separate from painting, with guards against nested ticks and seek dispatch.
- Edge autoscroll, Follow, scrubbing and J/K/L remain. All seven 0.10.0 shot-description tools are retained.
- Project schema 1 and Companion 0.4.0 / API 0.7 / Feedback 1 are unchanged. No module reimport is needed for an existing 0.4.0 installation.
- Six PL/EN PDF guides/changelogs carry the current release and fix. See `TEST_REPORT_0.10.1.md` and redacted QA evidence for validation details.

The confirmed diagnosis concerns playhead dragging; it does not establish a separate wheel-only crash. No new FPS or physical-switcher latency measurement is claimed. In the patched build, reopen the saved project or recovery copy, verify the position and rehearse manual navigation in the intended project.
