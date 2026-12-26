/* Druckfilter für den Brother QL-500: CUPS-Raster von stdin, Druckbefehle nach stdout.
 * Print filter for the Brother QL-500: CUPS raster on stdin, printer commands on stdout.
 *
 * Eigener Code. Befehlsfolge und Lage der Etiketten unter dem Druckkopf (720 Punkte, 300 dpi) sind an der Ausgabe
 * von Brothers eigenem Treiber geprüft. / Own code, command sequence and label offsets checked against Brother's driver.
 *
 * Die Druckerbeschreibung (QL-500.ppd) gibt im Seitenkopf mit / passed in the page header by the PPD:
 * cupsInteger5 Breite in mm (0 = aus der Seitenbreite), cupsInteger6 Länge in mm (0 = Endlosband), cupsInteger7 1 = Foto (Halbtöne). */
#include <cups/raster.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define KOPF 720
#define ZEILE (KOPF / 8)
#define RAND 35                                       /* 3 mm Vorschub vor und nach dem Druck auf Endlosband */
#define ENDLOS_MIN 300                                /* kürzer als 25,4 mm schiebt der QL-500 nicht aus */

typedef struct { int breite, laenge, versatz, punkte, vorschub; } Etikett;
static const Etikett etiketten[] = {                  /* mm, mm, erster Punkt, bedruckbare Punkte, Vorschub */
    {17, 54, 0, 165, 0}, {17, 87, 0, 165, 0}, {23, 23, 42, 236, 0}, {29, 90, 6, 306, 0}, {38, 90, 12, 413, 0}, {39, 48, 6, 425, 0},
    {52, 29, 0, 578, 0}, {62, 29, 12, 696, 0}, {62, 100, 12, 696, 0}, {12, 12, 113, 94, RAND}, {24, 24, 42, 236, 0}, {58, 58, 51, 618, 0},
    {12, 0, 29, 106, RAND}, {29, 0, 6, 306, RAND}, {38, 0, 12, 413, RAND}, {50, 0, 12, 554, RAND}, {54, 0, 0, 590, RAND}, {62, 0, 12, 696, RAND},
};
#define ANZAHL (sizeof etiketten / sizeof *etiketten)

static volatile sig_atomic_t abbruch;
static void beenden(int s) { (void)s; abbruch = 1; }

static const Etikett *finden(const cups_page_header2_t *k) {
    int b = (int)k->cupsInteger[5], l = (int)k->cupsInteger[6];
    if (b) { for (size_t i = 0; i < ANZAHL; i++) if (etiketten[i].breite == b && etiketten[i].laenge == l) return &etiketten[i]; return NULL; }
    double mm = (k->cupsPageSize[0] > 0 ? k->cupsPageSize[0] : k->PageSize[0]) * 25.4 / 72, ab = 1.5; const Etikett *e = NULL;
    for (size_t i = 0; i < ANZAHL; i++) if (!etiketten[i].laenge && fabs(etiketten[i].breite - mm) < ab) { ab = fabs(etiketten[i].breite - mm); e = &etiketten[i]; }
    return e;
}

static void seitenkopf(const Etikett *e, unsigned zeilen, int seite) {
    unsigned char z[] = {0x1b, 'i', 'z', 0x8e, e->laenge ? 0x0b : 0x0a, (unsigned char)e->breite, (unsigned char)e->laenge,
        zeilen & 255, zeilen >> 8 & 255, zeilen >> 16 & 255, zeilen >> 24 & 255, seite > 1, 0,
        0x1b, 'i', 'M', 0, 0x1b, 'i', 'd', (unsigned char)e->vorschub, 0};
    fwrite(z, 1, sizeof z, stdout);
}

/* Eine Seite: Graustufen auf schwarz/weiß bringen. Im Farbraum K ist 255 schwarz, sonst weiß. Der Kopf druckt von rechts nach links, deshalb gespiegelt. */
static int seite(cups_raster_t *r, const cups_page_header2_t *k, const Etikett *e, unsigned zeilen) {
    long b = k->cupsWidth, n = b < e->punkte ? b : e->punkte; int foto = k->cupsInteger[7] == 1, ok = 1, um = k->cupsColorSpace == CUPS_CSPACE_K ? 255 : 0;
    unsigned char *q = malloc(k->cupsBytesPerLine), aus[3 + ZEILE] = {'g', 0, ZEILE};
    float *f = calloc((size_t)n + 2, sizeof *f), *g = calloc((size_t)n + 2, sizeof *g);
    if (!q || !f || !g) { fputs("ERROR: Zu wenig Speicher\n", stderr); exit(1); }
    for (unsigned y = 0; y < zeilen; y++) {
        memset(aus + 3, 0, ZEILE);
        if (y < k->cupsHeight && ok && !abbruch) {
            if (cupsRasterReadPixels(r, q, k->cupsBytesPerLine) != k->cupsBytesPerLine) ok = 0;
            else for (long x = 0; x < n; x++) {
                int schwarz, grau = q[x] ^ um;
                if (foto) {                           /* Fehlerverteilung nach Floyd und Steinberg */
                    float w = grau + f[x + 1]; schwarz = w < 128; float d = w - (schwarz ? 0 : 255);
                    f[x + 2] += d * 7 / 16; g[x] += d * 3 / 16; g[x + 1] += d * 5 / 16; g[x + 2] += d / 16;
                } else schwarz = grau < 128;
                if (schwarz) { long p = e->versatz + e->punkte - 1 - x; aus[3 + p / 8] |= 0x80 >> (p % 8); }
            }
            float *t = f; f = g; g = t; memset(g, 0, ((size_t)n + 2) * sizeof *g);
        }
        fwrite(aus, 1, sizeof aus, stdout);           /* auch nach einem Abbruch zu Ende, sonst wartet der Drucker auf den Rest */
    }
    free(q); free(f); free(g);
    return ok;
}

int main(int argc, char **argv) {
    (void)argc; (void)argv;
    signal(SIGPIPE, SIG_IGN); signal(SIGTERM, beenden);
    cups_raster_t *r = cupsRasterOpen(0, CUPS_RASTER_READ);
    if (!r) { fputs("ERROR: Kein Rasterbild\n", stderr); return 1; }
    cups_page_header2_t k; int seiten = 0, fehler = 0;
    while (!abbruch && !fehler && cupsRasterReadHeader2(r, &k)) {
        const Etikett *e = finden(&k);
        if (k.cupsBitsPerPixel != 8 || k.cupsNumColors != 1 || k.HWResolution[0] != 300 || !k.cupsWidth || !k.cupsHeight || k.cupsHeight > 12000 || k.cupsBytesPerLine < k.cupsWidth) {
            fputs("ERROR: Rasterformat nicht unterstützt\n", stderr); fehler = 1; break;
        }
        if (!e) { fputs("ERROR: Diese Etikettengröße kennt der QL-500 nicht\n", stderr); fehler = 1; break; }
        if (!seiten) { static const unsigned char null[200]; fwrite(null, 1, sizeof null, stdout); fwrite("\x1b@", 1, 2, stdout); }
        else fputc(0x0c, stdout);                     /* vorige Seite drucken, es folgt eine weitere */
        fprintf(stderr, "PAGE: %d 1\n", ++seiten);
        unsigned zeilen = k.cupsHeight; if (!e->laenge && zeilen < ENDLOS_MIN - 2 * RAND) zeilen = ENDLOS_MIN - 2 * RAND;
        seitenkopf(e, zeilen, seiten);
        if (!seite(r, &k, e, zeilen)) { fputs("ERROR: Druckdaten unvollständig\n", stderr); fehler = 1; }
    }
    if (seiten) { fputc(0x1a, stdout); fflush(stdout); }     /* letzte Seite drucken und auswerfen */
    else if (!fehler && !abbruch) { fputs("ERROR: Keine Seiten\n", stderr); fehler = 1; }
    cupsRasterClose(r);
    return fehler || ferror(stdout);
}
