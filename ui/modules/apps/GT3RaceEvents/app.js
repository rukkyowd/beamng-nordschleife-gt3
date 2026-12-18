/* global angular, bngApi */
/*
 * GT3 Race Events - split out of GT3 Race Control v3.
 * Full-screen overlay: one-shot wipes (position / fastest lap / final lap / flags),
 * finish card and broadcast intro. Invisible unless an event fires.
 * Data in: guihooks.trigger('GT3RaceState', payload)
 */
/*
 * Single build stamp. The template query and the stylesheet query in app.html
 * carry it too, so an old CEF copy of this app cannot hide behind the same URL.
 */
var GT3_EVENTS_STAMP = '2026-12-18-service-16';

/* ---- track geometry (generated from GT3TrackMap and the surveyed spline) ---- */
var GT3_TRACK = {
  name: 'N\u00dcRBURGRING 24H',
  path: "M 60.68 160.11 L 60.27 160.53 L 59.86 160.94 L 59.45 161.36 L 59.04 161.78 L 58.64 162.19 L 58.23 162.61 L 57.82 163.03 L 57.41 163.44 L 56.99 163.85 L 56.55 164.24 L 56.1 164.6 L 55.63 164.96 L 55.17 165.31 L 54.69 165.65 L 54.21 165.98 L 53.73 166.3 L 53.23 166.6 L 52.68 166.73 L 52.36 166.32 L 52.27 165.75 L 52.06 165.22 L 51.54 165.2 L 51.1 165.57 L 50.69 165.99 L 50.32 166.44 L 50.12 166.98 L 50 167.56 L 49.93 168.14 L 49.84 168.71 L 49.74 169.29 L 49.63 169.86 L 49.5 170.43 L 49.36 171 L 49.21 171.56 L 49.03 172.12 L 48.85 172.67 L 48.67 173.23 L 48.48 173.78 L 48.3 174.34 L 48.12 174.89 L 47.94 175.45 L 47.75 176 L 47.62 176.57 L 47.6 177.15 L 47.74 177.71 L 48.04 178.21 L 48.47 178.6 L 48.98 178.88 L 49.5 179.14 L 50.03 179.38 L 50.56 179.63 L 51.05 179.94 L 51.34 180.43 L 51.37 181 L 51.12 181.52 L 50.65 181.86 L 50.13 182.12 L 49.62 182.39 L 49.1 182.67 L 48.59 182.95 L 48.09 183.25 L 47.58 183.53 L 47.08 183.83 L 46.59 184.15 L 46.12 184.49 L 45.65 184.84 L 45.21 185.22 L 44.77 185.6 L 44.34 185.99 L 43.92 186.4 L 43.51 186.81 L 43.12 187.25 L 42.74 187.69 L 42.38 188.15 L 42.04 188.62 L 41.71 189.1 L 41.39 189.59 L 41.09 190.09 L 40.79 190.6 L 40.51 191.11 L 40.19 191.6 L 39.74 191.93 L 39.16 192 L 38.63 191.79 L 38.26 191.35 L 38.14 190.79 L 38.31 190.24 L 38.7 189.81 L 39.12 189.4 L 39.53 188.98 L 39.94 188.57 L 40.34 188.15 L 40.75 187.74 L 41.17 187.32 L 41.58 186.91 L 41.99 186.5 L 42.4 186.09 L 42.82 185.68 L 43.23 185.26 L 43.64 184.85 L 44.05 184.44 L 44.43 183.99 L 44.68 183.47 L 44.83 182.91 L 44.87 182.33 L 44.79 181.76 L 44.63 181.2 L 44.46 180.64 L 44.35 180.07 L 44.34 179.49 L 44.41 178.91 L 44.58 178.36 L 44.75 177.8 L 44.92 177.24 L 45.1 176.69 L 45.28 176.13 L 45.47 175.58 L 45.65 175.02 L 45.82 174.47 L 45.99 173.91 L 46.15 173.35 L 46.34 172.79 L 46.53 172.24 L 46.72 171.69 L 46.89 171.13 L 47.05 170.57 L 47.23 170.01 L 47.41 169.46 L 47.58 168.9 L 47.75 168.34 L 47.79 167.77 L 47.55 167.24 L 47.1 166.88 L 46.57 166.64 L 46.03 166.41 L 45.5 166.17 L 44.97 165.92 L 44.44 165.69 L 43.91 165.45 L 43.4 165.16 L 43.01 164.73 L 42.77 164.2 L 42.74 163.63 L 42.88 163.07 L 43.18 162.57 L 43.54 162.11 L 43.91 161.66 L 44.29 161.22 L 44.67 160.77 L 45.04 160.32 L 45.41 159.87 L 45.78 159.42 L 46.15 158.97 L 46.52 158.52 L 46.9 158.07 L 47.26 157.62 L 47.63 157.17 L 48 156.71 L 48.37 156.26 L 48.74 155.81 L 49.11 155.36 L 49.5 154.92 L 49.92 154.52 L 50.4 154.19 L 50.92 153.92 L 51.46 153.71 L 52.03 153.55 L 52.59 153.41 L 53.16 153.27 L 53.72 153.13 L 54.29 152.99 L 54.86 152.84 L 55.42 152.68 L 55.98 152.52 L 56.54 152.37 L 57.11 152.23 L 57.67 152.09 L 58.24 151.94 L 58.8 151.79 L 59.36 151.64 L 59.93 151.49 L 60.49 151.34 L 61.05 151.19 L 61.62 151.05 L 62.18 150.9 L 62.74 150.75 L 63.3 150.57 L 63.8 150.29 L 64.1 149.8 L 64.29 149.25 L 64.65 148.8 L 65.11 148.45 L 65.66 148.29 L 66.23 148.17 L 66.8 148.05 L 67.37 147.9 L 67.93 147.75 L 68.5 147.61 L 69.06 147.46 L 69.63 147.31 L 70.15 147.07 L 70.53 146.63 L 70.63 146.07 L 70.52 145.5 L 70.19 145.03 L 69.84 144.57 L 69.49 144.1 L 69.14 143.63 L 68.82 143.14 L 68.49 142.66 L 68.08 142.26 L 67.52 142.2 L 67.04 142.51 L 66.66 142.96 L 66.36 143.45 L 66.06 143.96 L 65.78 144.47 L 65.5 144.97 L 65.21 145.48 L 64.9 145.97 L 64.51 146.4 L 64.06 146.77 L 63.58 147.1 L 63.09 147.41 L 62.58 147.68 L 62.05 147.91 L 61.51 148.13 L 60.97 148.35 L 60.41 148.49 L 59.83 148.51 L 59.25 148.45 L 58.7 148.27 L 58.18 148 L 57.67 147.72 L 57.16 147.44 L 56.65 147.15 L 56.14 146.87 L 55.62 146.59 L 55.08 146.37 L 54.53 146.19 L 53.96 146.04 L 53.39 145.95 L 52.81 145.88 L 52.23 145.82 L 51.65 145.75 L 51.07 145.68 L 50.49 145.62 L 49.91 145.68 L 49.37 145.9 L 48.84 146.13 L 48.26 146.2 L 47.7 146.05 L 47.24 145.69 L 46.81 145.3 L 46.41 144.88 L 46.09 144.39 L 45.85 143.86 L 45.64 143.31 L 45.35 142.81 L 44.89 142.44 L 44.41 142.12 L 43.92 141.79 L 43.52 141.38 L 43.28 140.85 L 43.13 140.28 L 42.89 139.76 L 42.43 139.41 L 41.87 139.26 L 41.29 139.16 L 40.72 139.05 L 40.15 138.94 L 39.57 138.83 L 39 138.72 L 38.43 138.61 L 37.88 138.39 L 37.47 137.99 L 37.21 137.47 L 37.15 136.89 L 37.11 136.31 L 36.98 135.75 L 36.69 135.25 L 36.29 134.82 L 35.83 134.47 L 35.35 134.13 L 34.88 133.79 L 34.42 133.44 L 33.95 133.09 L 33.48 132.75 L 33.01 132.41 L 32.54 132.06 L 32.07 131.72 L 31.6 131.37 L 31.12 131.02 L 30.65 130.68 L 30.18 130.33 L 29.71 129.99 L 29.24 129.65 L 28.78 129.28 L 28.34 128.9 L 27.94 128.48 L 27.54 128.05 L 27.18 127.59 L 26.83 127.12 L 26.48 126.66 L 26.12 126.2 L 25.77 125.74 L 25.42 125.27 L 25.07 124.82 L 24.71 124.36 L 24.36 123.9 L 24 123.44 L 23.65 122.98 L 23.29 122.52 L 22.93 122.06 L 22.58 121.59 L 22.24 121.11 L 22 120.59 L 21.87 120.02 L 21.81 119.44 L 21.78 118.85 L 21.75 118.27 L 21.73 117.69 L 21.77 117.11 L 21.94 116.55 L 22.17 116.01 L 22.41 115.48 L 22.66 114.95 L 22.91 114.42 L 23.15 113.89 L 23.38 113.35 L 23.56 112.8 L 23.7 112.23 L 23.81 111.66 L 23.9 111.08 L 24 110.51 L 24.1 109.93 L 24.19 109.36 L 24.28 108.78 L 24.36 108.2 L 24.41 107.62 L 24.42 107.03 L 24.41 106.45 L 24.38 105.87 L 24.35 105.29 L 24.31 104.7 L 24.27 104.12 L 24.24 103.54 L 24.19 102.96 L 24.13 102.38 L 24.05 101.81 L 23.94 101.24 L 23.82 100.67 L 23.68 100.1 L 23.53 99.54 L 23.36 98.99 L 23.19 98.43 L 22.98 97.89 L 22.77 97.34 L 22.55 96.8 L 22.32 96.27 L 22.08 95.73 L 21.85 95.2 L 21.62 94.66 L 21.39 94.12 L 21.17 93.58 L 20.95 93.04 L 20.74 92.5 L 20.55 91.95 L 20.35 91.4 L 20.16 90.84 L 19.96 90.3 L 19.76 89.75 L 19.55 89.2 L 19.35 88.66 L 19.14 88.11 L 18.91 87.57 L 18.63 87.06 L 18.31 86.57 L 17.98 86.1 L 17.61 85.65 L 17.21 85.23 L 16.78 84.83 L 16.33 84.46 L 15.85 84.13 L 15.35 83.82 L 14.83 83.56 L 14.31 83.31 L 13.78 83.05 L 13.26 82.8 L 12.73 82.54 L 12.21 82.29 L 11.69 82.02 L 11.22 81.68 L 10.88 81.21 L 10.72 80.65 L 10.76 80.07 L 10.96 79.53 L 11.34 79.1 L 11.83 78.79 L 12.37 78.58 L 12.91 78.37 L 13.46 78.16 L 14 77.96 L 14.55 77.76 L 15.09 77.55 L 15.64 77.35 L 16.18 77.14 L 16.73 76.93 L 17.26 76.71 L 17.79 76.47 L 18.32 76.23 L 18.82 75.94 L 19.26 75.56 L 19.69 75.17 L 20.13 74.78 L 20.58 74.42 L 21.06 74.09 L 21.56 73.79 L 22.06 73.49 L 22.54 73.17 L 22.99 72.81 L 23.41 72.4 L 23.82 71.99 L 24.23 71.58 L 24.64 71.17 L 25.05 70.76 L 25.46 70.35 L 25.88 69.95 L 26.31 69.56 L 26.75 69.18 L 27.21 68.83 L 27.68 68.48 L 28.14 68.14 L 28.59 67.76 L 29.01 67.37 L 29.43 66.96 L 29.83 66.54 L 30.21 66.1 L 30.56 65.63 L 30.86 65.13 L 31.12 64.61 L 31.37 64.08 L 31.61 63.55 L 31.84 63.02 L 32.08 62.49 L 32.31 61.96 L 32.55 61.42 L 32.77 60.89 L 32.88 60.32 L 32.88 59.73 L 32.87 59.15 L 32.86 58.57 L 32.85 57.98 L 32.89 57.4 L 33.05 56.84 L 33.35 56.34 L 33.75 55.93 L 34.24 55.61 L 34.74 55.3 L 35.16 54.91 L 35.44 54.4 L 35.62 53.85 L 35.5 53.3 L 35.13 52.85 L 34.81 52.37 L 34.75 51.79 L 34.98 51.27 L 35.38 50.85 L 35.82 50.46 L 36.26 50.07 L 36.7 49.69 L 37.18 49.36 L 37.65 49.02 L 38.14 48.69 L 38.61 48.35 L 39.09 48.01 L 39.56 47.67 L 39.99 47.28 L 40.4 46.86 L 40.79 46.42 L 41.18 45.99 L 41.58 45.56 L 41.97 45.13 L 42.39 44.73 L 42.83 44.34 L 43.26 43.94 L 43.69 43.56 L 44.13 43.17 L 44.56 42.77 L 44.99 42.38 L 45.43 41.99 L 45.86 41.6 L 46.26 41.18 L 46.62 40.71 L 46.98 40.25 L 47.33 39.79 L 47.67 39.31 L 48.01 38.84 L 48.31 38.34 L 48.54 37.81 L 48.67 37.24 L 48.71 36.66 L 48.67 36.07 L 48.54 35.5 L 48.42 34.93 L 48.29 34.36 L 48.16 33.79 L 48.04 33.22 L 47.91 32.65 L 47.75 32.09 L 47.39 31.64 L 46.89 31.35 L 46.32 31.25 L 45.73 31.26 L 45.15 31.27 L 44.58 31.17 L 44.06 30.91 L 43.56 30.6 L 43.07 30.29 L 42.58 29.97 L 42.12 29.62 L 41.66 29.26 L 41.21 28.89 L 40.79 28.49 L 40.53 27.98 L 40.52 27.41 L 40.7 26.86 L 41.13 26.47 L 41.65 26.21 L 42.18 25.98 L 42.71 25.73 L 43.23 25.47 L 43.74 25.21 L 44.26 24.93 L 44.75 24.62 L 45.21 24.26 L 45.67 23.91 L 46.12 23.54 L 46.56 23.16 L 46.89 22.68 L 47.1 22.14 L 47.17 21.57 L 47.25 20.99 L 47.44 20.44 L 47.72 19.94 L 48.04 19.45 L 48.36 18.96 L 48.69 18.48 L 49.02 18 L 49.41 17.57 L 49.85 17.2 L 50.36 16.92 L 50.91 16.72 L 51.47 16.57 L 52.05 16.58 L 52.62 16.7 L 53.19 16.83 L 53.74 17.03 L 54.24 17.33 L 54.72 17.66 L 55.21 17.98 L 55.68 18.32 L 56.15 18.66 L 56.62 19.01 L 57.09 19.36 L 57.55 19.71 L 58.02 20.06 L 58.48 20.42 L 58.84 20.87 L 59.04 21.41 L 59.24 21.96 L 59.63 22.38 L 60.18 22.53 L 60.68 22.26 L 60.99 21.77 L 61.34 21.3 L 61.8 20.96 L 62.35 20.78 L 62.93 20.7 L 63.51 20.65 L 64.09 20.6 L 64.67 20.57 L 65.26 20.56 L 65.84 20.54 L 66.42 20.52 L 67 20.51 L 67.59 20.5 L 68.17 20.49 L 68.75 20.48 L 69.33 20.52 L 69.9 20.64 L 70.46 20.8 L 71.02 20.96 L 71.58 21.11 L 72.14 21.26 L 72.71 21.4 L 73.28 21.49 L 73.84 21.35 L 74.3 20.99 L 74.65 20.53 L 74.96 20.04 L 75.24 19.52 L 75.44 18.98 L 75.55 18.41 L 75.58 17.82 L 75.55 17.24 L 75.54 16.67 L 75.64 16.1 L 75.97 15.63 L 76.47 15.35 L 77 15.11 L 77.54 14.89 L 78.08 14.68 L 78.63 14.47 L 79.18 14.29 L 79.73 14.1 L 80.29 13.92 L 80.84 13.75 L 81.4 13.58 L 81.97 13.42 L 82.53 13.27 L 83.1 13.13 L 83.67 13 L 84.24 12.9 L 84.81 12.79 L 85.39 12.69 L 85.96 12.58 L 86.53 12.46 L 87.11 12.36 L 87.68 12.26 L 88.26 12.15 L 88.83 12.05 L 89.41 11.95 L 89.98 11.83 L 90.53 11.63 L 91.04 11.35 L 91.52 11.02 L 92 10.69 L 92.48 10.35 L 92.96 10.02 L 93.44 9.69 L 93.92 9.36 L 94.4 9.02 L 94.87 8.68 L 95.35 8.35 L 95.87 8.09 L 96.45 8 L 97.03 8 L 97.57 8.21 L 97.99 8.6 L 98.25 9.12 L 98.37 9.69 L 98.48 10.26 L 98.54 10.84 L 98.52 11.42 L 98.46 12 L 98.39 12.58 L 98.33 13.16 L 98.26 13.74 L 98.21 14.32 L 98.17 14.9 L 98.15 15.48 L 98.15 16.07 L 98.17 16.65 L 98.19 17.23 L 98.2 17.82 L 98.22 18.4 L 98.24 18.98 L 98.31 19.56 L 98.43 20.13 L 98.57 20.69 L 98.73 21.25 L 98.93 21.8 L 99.14 22.35 L 99.4 22.87 L 99.71 23.36 L 100.08 23.82 L 100.45 24.26 L 100.84 24.7 L 101.24 25.13 L 101.69 25.5 L 102.16 25.84 L 102.64 26.18 L 103.11 26.51 L 103.61 26.81 L 104.14 27.06 L 104.67 27.3 L 105.21 27.53 L 105.74 27.76 L 106.28 28 L 106.81 28.24 L 107.34 28.47 L 107.88 28.7 L 108.42 28.93 L 108.96 29.15 L 109.53 29.28 L 110.11 29.34 L 110.69 29.34 L 111.27 29.32 L 111.86 29.31 L 112.44 29.31 L 113.02 29.3 L 113.61 29.3 L 114.19 29.31 L 114.77 29.34 L 115.35 29.41 L 115.92 29.49 L 116.5 29.56 L 117.08 29.64 L 117.66 29.72 L 118.23 29.81 L 118.81 29.89 L 119.38 29.98 L 119.96 30.07 L 120.53 30.15 L 121.11 30.23 L 121.68 30.34 L 122.25 30.46 L 122.81 30.61 L 123.37 30.78 L 123.92 30.96 L 124.47 31.13 L 125.03 31.31 L 125.58 31.48 L 126.13 31.67 L 126.68 31.87 L 127.21 32.11 L 127.71 32.41 L 128.19 32.73 L 128.66 33.08 L 129.1 33.45 L 129.53 33.85 L 129.97 34.23 L 130.42 34.6 L 130.89 34.93 L 131.39 35.24 L 131.9 35.52 L 132.41 35.8 L 132.93 36.06 L 133.45 36.32 L 133.97 36.57 L 134.5 36.82 L 135.04 37.04 L 135.6 37.16 L 136.18 37.16 L 136.76 37.09 L 137.33 37 L 137.9 36.86 L 138.43 36.64 L 138.95 36.38 L 139.47 36.11 L 139.99 35.85 L 140.51 35.58 L 141.02 35.31 L 141.51 35 L 141.99 34.67 L 142.47 34.33 L 142.94 33.99 L 143.41 33.64 L 143.88 33.3 L 144.34 32.95 L 144.78 32.57 L 145.22 32.19 L 145.66 31.8 L 146.15 31.48 L 146.68 31.24 L 147.23 31.06 L 147.81 30.96 L 148.39 30.88 L 148.96 30.8 L 149.54 30.72 L 150.12 30.65 L 150.69 30.57 L 151.27 30.5 L 151.85 30.44 L 152.43 30.37 L 153 30.26 L 153.56 30.12 L 154.13 29.97 L 154.7 29.88 L 155.26 30 L 155.71 30.36 L 155.97 30.87 L 155.98 31.45 L 155.83 32.02 L 155.56 32.53 L 155.13 32.92 L 154.68 33.29 L 154.22 33.65 L 153.75 33.99 L 153.27 34.33 L 152.78 34.64 L 152.33 35.01 L 151.9 35.41 L 151.46 35.78 L 150.97 36.1 L 150.49 36.43 L 150.01 36.76 L 149.54 37.1 L 149.03 37.38 L 148.51 37.66 L 148.09 38.06 L 147.98 38.62 L 148.22 39.14 L 148.71 39.44 L 149.29 39.4 L 149.72 39.03 L 149.98 38.51 L 150.24 37.99 L 150.59 37.52 L 151.03 37.14 L 151.49 36.78 L 151.96 36.43 L 152.45 36.11 L 152.98 35.88 L 153.54 35.71 L 154.1 35.55 L 154.66 35.39 L 155.22 35.23 L 155.78 35.06 L 156.35 34.9 L 156.91 34.74 L 157.47 34.59 L 158.04 34.45 L 158.62 34.38 L 159.19 34.33 L 159.77 34.28 L 160.35 34.22 L 160.9 34.06 L 161.41 33.77 L 161.87 33.42 L 162.34 33.07 L 162.8 32.72 L 163.26 32.37 L 163.7 31.98 L 164.11 31.57 L 164.48 31.12 L 164.81 30.65 L 165.14 30.17 L 165.44 29.68 L 165.65 29.14 L 165.68 28.56 L 165.59 27.99 L 165.5 27.42 L 165.45 26.85 L 165.56 26.28 L 165.84 25.78 L 166.18 25.31 L 166.52 24.84 L 166.86 24.36 L 167.19 23.88 L 167.55 23.42 L 168.02 23.08 L 168.57 22.9 L 169.15 22.89 L 169.71 23.05 L 170.23 23.32 L 170.74 23.61 L 171.25 23.88 L 171.79 24.11 L 172.35 24.27 L 172.92 24.4 L 173.48 24.55 L 174.04 24.71 L 174.59 24.9 L 175.15 25.08 L 175.7 25.26 L 176.24 25.48 L 176.74 25.78 L 177.18 26.16 L 177.54 26.62 L 177.86 27.11 L 178.17 27.6 L 178.52 28.07 L 178.94 28.46 L 179.45 28.75 L 179.98 28.99 L 180.53 29.17 L 181.11 29.19 L 181.69 29.27 L 182.24 29.45 L 182.72 29.78 L 183.11 30.21 L 183.49 30.65 L 183.86 31.1 L 184.23 31.55 L 184.6 32 L 184.97 32.45 L 185.31 32.93 L 185.59 33.43 L 185.74 34 L 185.76 34.58 L 185.67 35.15 L 185.41 35.68 L 185.15 36.2 L 184.89 36.72 L 184.64 37.24 L 184.43 37.78 L 184.23 38.33 L 184.04 38.87 L 183.88 39.43 L 183.81 40.01 L 183.93 40.57 L 184.24 41.06 L 184.63 41.49 L 185.04 41.9 L 185.51 42.23 L 186.04 42.47 L 186.6 42.63 L 187.17 42.74 L 187.74 42.85 L 188.27 43.07 L 188.71 43.45 L 188.94 43.97 L 189.03 44.55 L 189.08 45.13 L 189.12 45.71 L 189.15 46.29 L 189.18 46.88 L 189.23 47.46 L 189.28 48.04 L 189.27 48.62 L 189.1 49.18 L 188.73 49.62 L 188.26 49.95 L 187.7 50.1 L 187.12 50.1 L 186.53 50.06 L 185.95 50.02 L 185.37 49.97 L 184.79 49.91 L 184.21 49.84 L 183.63 49.76 L 183.05 49.68 L 182.47 49.62 L 181.89 49.6 L 181.32 49.71 L 180.83 50.02 L 180.5 50.49 L 180.33 51.05 L 180.18 51.61 L 179.91 52.13 L 179.56 52.59 L 179.18 53.04 L 178.82 53.49 L 178.45 53.94 L 178.08 54.39 L 177.73 54.86 L 177.43 55.36 L 177.18 55.88 L 176.96 56.42 L 176.75 56.96 L 176.56 57.51 L 176.43 58.07 L 176.48 58.65 L 176.54 59.23 L 176.59 59.81 L 176.65 60.39 L 176.66 60.97 L 176.6 61.55 L 176.54 62.13 L 176.52 62.72 L 176.53 63.3 L 176.54 63.88 L 176.55 64.47 L 176.56 65.05 L 176.46 65.62 L 176.23 66.15 L 175.86 66.61 L 175.46 67.03 L 175.05 67.45 L 174.57 67.77 L 174.03 68 L 173.47 68.14 L 172.9 68.25 L 172.33 68.37 L 171.76 68.51 L 171.21 68.71 L 170.72 69.03 L 170.28 69.41 L 169.87 69.82 L 169.45 70.23 L 169.03 70.63 L 168.61 71.04 L 168.2 71.46 L 167.79 71.88 L 167.42 72.32 L 167.1 72.81 L 166.83 73.32 L 166.57 73.84 L 166.32 74.36 L 166.06 74.88 L 165.79 75.4 L 165.52 75.92 L 165.24 76.43 L 164.89 76.9 L 164.51 77.34 L 164.09 77.74 L 163.64 78.12 L 163.15 78.43 L 162.63 78.68 L 162.09 78.92 L 161.58 79.19 L 161.1 79.53 L 160.64 79.89 L 160.17 80.23 L 159.67 80.54 L 159.15 80.81 L 158.6 80.99 L 158.03 81.12 L 157.46 81.22 L 156.88 81.31 L 156.31 81.42 L 155.74 81.55 L 155.17 81.7 L 154.62 81.88 L 154.06 82.07 L 153.51 82.26 L 152.96 82.45 L 152.41 82.65 L 151.86 82.83 L 151.3 83 L 150.74 83.16 L 150.17 83.27 L 149.59 83.35 L 149.01 83.41 L 148.42 83.43 L 147.84 83.39 L 147.27 83.25 L 146.76 82.98 L 146.29 82.64 L 145.87 82.24 L 145.45 81.83 L 145.01 81.45 L 144.56 81.08 L 144.06 80.78 L 143.51 80.61 L 142.93 80.61 L 142.37 80.77 L 141.85 81.03 L 141.34 81.33 L 140.85 81.63 L 140.35 81.95 L 139.87 82.27 L 139.38 82.59 L 138.89 82.91 L 138.4 83.23 L 137.98 83.63 L 137.74 84.16 L 137.73 84.73 L 137.98 85.25 L 138.33 85.72 L 138.7 86.17 L 139.1 86.6 L 139.55 86.96 L 140.04 87.28 L 140.56 87.55 L 141.09 87.8 L 141.63 88.02 L 142.17 88.24 L 142.71 88.45 L 143.26 88.66 L 143.8 88.87 L 144.35 89.06 L 144.9 89.24 L 145.45 89.43 L 145.99 89.66 L 146.41 90.05 L 146.73 90.54 L 147.04 91.03 L 147.34 91.53 L 147.56 92.07 L 147.71 92.64 L 147.86 93.2 L 148 93.77 L 148.12 94.34 L 148.12 94.92 L 148.05 95.5 L 147.92 96.07 L 147.72 96.61 L 147.44 97.12 L 147.09 97.59 L 146.68 98 L 146.22 98.36 L 145.72 98.66 L 145.2 98.94 L 144.68 99.2 L 144.16 99.47 L 143.64 99.73 L 143.12 100 L 142.6 100.26 L 142.08 100.52 L 141.57 100.8 L 141.06 101.09 L 140.55 101.37 L 140.04 101.66 L 139.53 101.95 L 139.02 102.23 L 138.51 102.52 L 138 102.8 L 137.49 103.09 L 136.98 103.37 L 136.47 103.66 L 135.96 103.95 L 135.46 104.23 L 134.95 104.52 L 134.44 104.81 L 133.93 105.1 L 133.42 105.38 L 132.92 105.67 L 132.41 105.96 L 131.9 106.25 L 131.4 106.54 L 130.89 106.84 L 130.38 107.13 L 129.88 107.42 L 129.37 107.7 L 128.86 107.99 L 128.35 108.27 L 127.84 108.56 L 127.33 108.84 L 126.82 109.13 L 126.31 109.42 L 125.8 109.7 L 125.29 109.99 L 124.78 110.27 L 124.27 110.56 L 123.76 110.84 L 123.25 111.13 L 122.75 111.42 L 122.24 111.7 L 121.73 111.99 L 121.23 112.29 L 120.72 112.58 L 120.22 112.88 L 119.71 113.17 L 119.21 113.46 L 118.7 113.75 L 118.19 114.04 L 117.69 114.33 L 117.18 114.63 L 116.68 114.92 L 116.17 115.21 L 115.67 115.51 L 115.16 115.8 L 114.66 116.1 L 114.16 116.4 L 113.66 116.7 L 113.16 117 L 112.66 117.3 L 112.16 117.59 L 111.65 117.89 L 111.15 118.19 L 110.65 118.48 L 110.15 118.78 L 109.64 119.08 L 109.14 119.37 L 108.64 119.67 L 108.14 119.97 L 107.64 120.26 L 107.13 120.55 L 106.63 120.85 L 106.12 121.14 L 105.62 121.43 L 105.11 121.73 L 104.61 122.03 L 104.11 122.32 L 103.61 122.62 L 103.11 122.92 L 102.61 123.22 L 102.1 123.51 L 101.6 123.81 L 101.1 124.11 L 100.6 124.41 L 100.1 124.71 L 99.59 125 L 99.09 125.3 L 98.59 125.6 L 98.09 125.89 L 97.59 126.19 L 97.08 126.49 L 96.58 126.79 L 96.08 127.09 L 95.58 127.38 L 95.08 127.68 L 94.57 127.98 L 94.07 128.28 L 93.57 128.57 L 93.06 128.87 L 92.57 129.17 L 92.07 129.48 L 91.58 129.8 L 91.12 130.16 L 90.68 130.54 L 90.28 130.97 L 89.89 131.4 L 89.5 131.84 L 89.12 132.28 L 88.74 132.72 L 88.36 133.16 L 87.97 133.6 L 87.59 134.04 L 87.21 134.49 L 86.82 134.93 L 86.44 135.36 L 86.06 135.8 L 85.67 136.24 L 85.29 136.68 L 84.9 137.12 L 84.53 137.56 L 84.16 138.02 L 83.82 138.49 L 83.51 138.98 L 83.24 139.49 L 82.98 140.02 L 82.71 140.53 L 82.4 141.03 L 82.06 141.5 L 81.65 141.91 L 81.22 142.31 L 80.79 142.7 L 80.36 143.09 L 79.92 143.48 L 79.49 143.87 L 79.1 144.3 L 78.77 144.78 L 78.51 145.31 L 78.3 145.85 L 77.96 146.31 L 77.43 146.53 L 76.85 146.48 L 76.28 146.36 L 75.7 146.41 L 75.17 146.64 L 74.67 146.95 L 74.2 147.29 L 73.71 147.6 L 73.21 147.91 L 72.73 148.24 L 72.26 148.59 L 71.79 148.94 L 71.32 149.29 L 70.89 149.67 L 70.51 150.12 L 70.11 150.54 L 69.69 150.95 L 69.28 151.37 L 68.87 151.78 L 68.46 152.2 L 68.05 152.61 L 67.65 153.03 L 67.24 153.46 L 66.84 153.88 L 66.43 154.3 L 66.02 154.71 L 65.61 155.13 L 65.2 155.54 L 64.79 155.96 L 64.37 156.37 L 63.96 156.78 L 63.54 157.19 L 63.13 157.61 L 62.72 158.02 L 62.32 158.44 L 61.91 158.86 L 61.5 159.27 L 61.09 159.69 Z",
  lengthM: 25369,
  widthM: '7.3\u201320.7',
  climbM: 293,
  sections: 65,
  elevation: [390.9,388.7,384.9,380.6,380.2,378.4,375.6,370.1,362.5,354.5,346.6,340.3,338.6,341.6,349.3,360.7,369.8,375.5,378.7,380.2,377,369.3,363.1,361.7,363.7,369.1,377.9,386.4,392,401.7,398.7,386.4,372.4,361.1,357.1,354.1,352,351.9,351.8,353.1,341.9,334.1,333.3,334.3,349.3,354.1,355.6,357.1,357.9,352.4,338.2,331.9,331.4,326.8,319.5,312.7,304.8,290.8,279,265.2,249.4,233.8,223.1,234.1,241.2,249.5,251.7,246.7,243.3,241.8,237.5,233.2,232.2,232.6,221.1,207.8,196,183.9,172.5,165.6,157.4,147.4,138.9,128.4,116.9,108.4,120.2,132,130.3,133.9,135.2,133.2,135.4,144.6,152.6,161.8,166.6,175,177.6,183.6,193.2,204.7,218.8,231.2,243,256.3,270.1,281.1,289.9,298.4,308.1,312.8,321.9,330.6,331.6,327.9,331.6,343.4,356,374.1,389.4,389,382.1,375,366.5,354.5,358.7,347.2,331.9,317.3,313.1,322.2,324.3,334.4,328.8,314.4,310,314.8,320.6,319.1,307.3,309.8,308.8,305.8,306.5,309.4,316.1,323.9,323.2,325.6,323.6,334.4,335.5,327.3,328.7,327.8,325.3,323,323.5,324.2,324.9,325.8,328.7,335,342.7,348.7,354.3,359,360.6,358.7,354.4,362.2,372.6,380.6,389.5,394.4,394.1,393.3,392.3,390.9]
};
/* ---- end track geometry ---- */

angular.module('beamng.apps').directive('gt3RaceEvents', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3RaceEvents/app.html?v=' + GT3_EVENTS_STAMP,
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var destroyed = false;
      var pendingUiTimeouts = [];
      function scheduleUi(fn, delay) {
        var handle;
        handle = $timeout(function () {
          var index = pendingUiTimeouts.indexOf(handle);
          if (index !== -1) pendingUiTimeouts.splice(index, 1);
          if (!destroyed) fn();
        }, delay);
        pendingUiTimeouts.push(handle);
        return handle;
      }
      function cancelUiTimeout(handle) {
        if (!handle) return;
        $timeout.cancel(handle);
        var index = pendingUiTimeouts.indexOf(handle);
        if (index !== -1) pendingUiTimeouts.splice(index, 1);
      }
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var NODE_COUNT = 1268;
      var WIPE_MS = 2800;

      var hud = scope.hud = {
        feed: false, live: false,
        trackName: 'NORDSCHLEIFE 24H', series: 'GT3', raceName: 'RACE 01',
        lap: null, laps: null, flag: 'green',
        total: 0, me: null,
        wipes: [], finish: null, intro: null,
        frame: {}
      };

      /* -------- build stamp, Lua-link state and diagnostics --------
         The garage footer shows which build is running and whether engine
         payloads are still arriving. Clicking it opens a drawer with the last
         payload and the last engine call, so a stale UI or a silent bridge is
         visible in game instead of only in a log. */
      scope.build = {stamp: GT3_EVENTS_STAMP, label: 'GT3 HUD v6 \u00B7 ' + GT3_EVENTS_STAMP};
      var diag = scope.diag = {calls: 0, lastCall: '', lastError: '', frame: '', elementId: '',
                               payloadSource: 'none', payloadText: '', copied: false,
                               lastSession: null, lastRace: null};
      scope.diagOpen = false;
      var lastLinkAt = 0;
      var link = scope.link = {state: 'waiting', ageMs: null, title: 'Lua link: waiting for a payload'};

      function errorText(e) {
        if (e == null) return '';
        if (typeof e === 'string') return e;
        return String(e.message || e);
      }
      function recordError(text) {
        diag.lastError = String(text || '').slice(0, 400);
      }
      /* Every engine call from this app goes through emit: it records the call
         and turns a bridge failure into one diagnosable engine log line instead
         of an uncaught CEF exception. It must never throw. */
      function emit(code) {
        var text = String(code);
        diag.calls++;
        diag.lastCall = text.length > 600 ? text.slice(0, 600) + '\u2026' : text;
        try {
          bngApi.engineLua(text);
          return true;
        } catch (e) {
          recordError(errorText(e));
          try {
            bngApi.engineLua("log('E','GT3-Garage','ui call failed: " +
              String(errorText(e)).replace(/[\\'\r\n\t]/g, ' ').slice(0, 200) + "')");
          } catch (ignored) { /* engine bridge unavailable */ }
          return false;
        }
      }
      var raceFeedStorageKey = 'gt3RaceControlFeedEnabled';
      function readRaceFeedPreference() {
        try { return !window.localStorage || window.localStorage.getItem(raceFeedStorageKey) !== '0'; }
        catch (e) { return true; }
      }
      scope.raceControlFeedEnabled = readRaceFeedPreference();
      scope.setRaceControlFeedEnabled = function (enabled) {
        scope.raceControlFeedEnabled = enabled === true;
        try {
          if (window.localStorage) window.localStorage.setItem(raceFeedStorageKey, scope.raceControlFeedEnabled ? '1' : '0');
        } catch (e) { /* The session choice still works if CEF storage is disabled. */ }
        emit('if extensions.gt3RaceControl and extensions.gt3RaceControl.setFeedEnabled then extensions.gt3RaceControl.setFeedEnabled(' +
          (scope.raceControlFeedEnabled ? 'true' : 'false') + ') end');
      };
      scope.$on('GT3RaceControlFeedPreference', function (_, preference) {
        if (!preference || typeof preference.enabled !== 'boolean') return;
        scope.$evalAsync(function () {
          scope.raceControlFeedEnabled = preference.enabled;
          try {
            if (window.localStorage) window.localStorage.setItem(raceFeedStorageKey, preference.enabled ? '1' : '0');
          } catch (e) { /* The engine preference remains authoritative. */ }
        });
      });
      emit('if extensions.gt3RaceControl and extensions.gt3RaceControl.publishFeedPreference then extensions.gt3RaceControl.publishFeedPreference() end');
      function refreshLink() {
        var age = lastLinkAt ? Date.now() - lastLinkAt : null;
        var state = age == null ? 'waiting' : age <= STALE_MS ? 'live' : age <= 3000 ? 'waiting' : 'silent';
        link.state = state;
        link.ageMs = age;
        link.title = 'Lua link: ' + (state === 'live' ? 'payloads arriving'
          : state === 'waiting' ? (age == null ? 'waiting for the first payload' : 'waiting for the next payload')
          : 'no payload for ' + Math.round(age / 1000) + ' s');
      }
      function payloadSummary(ref, limit) {
        if (!ref) return 'no payload received yet';
        var text;
        try { text = JSON.stringify(ref); } catch (e) { return 'payload not serializable: ' + errorText(e); }
        if (text == null) text = String(text);
        if (text.length > limit) text = text.slice(0, limit) + '\u2026 (' + text.length + ' chars)';
        return text;
      }
      scope.toggleDiag = function () {
        scope.diagOpen = !scope.diagOpen;
        if (!scope.diagOpen) return;
        var el = element[0] || {};
        diag.frame = (frameSize.w || 0) + ' x ' + (frameSize.h || 0) + ' @ ' + ((hud.frame && hud.frame.transform) || 'n/a');
        diag.elementId = el.id || ('(no id)' + (el.className ? ' .' + el.className : ''));
        diag.payloadSource = diag.lastSession ? 'GT3SessionFlow' : diag.lastRace ? 'GT3RaceState' : 'none';
        diag.payloadText = payloadSummary(diag.lastSession || diag.lastRace, 4000);
        diag.copied = false;
        refreshLink();
      };
      scope.copyDiag = function () {
        var text = 'build ' + GT3_EVENTS_STAMP + '\n' +
          'lua link ' + link.state + (link.ageMs == null ? ' (no payload)' : ' (' + link.ageMs + ' ms ago)') + '\n' +
          'frame ' + diag.frame + '\nelement ' + diag.elementId + '\n' +
          'engine calls ' + diag.calls + '\nlast call ' + (diag.lastCall || '-') + '\n' +
          'last error ' + (diag.lastError || 'none') + '\npayload ' + diag.payloadSource + '\n' + diag.payloadText;
        var copied = false;
        try {
          var nav = window.navigator;
          if (nav && nav.clipboard && nav.clipboard.writeText) {
            nav.clipboard.writeText(text);
            copied = true;
          }
        } catch (e) { copied = false; }
        if (!copied) {
          try {
            var doc = window.document;
            var area = doc.createElement('textarea');
            area.value = text;
            area.setAttribute('readonly', 'readonly');
            area.style.position = 'fixed';
            area.style.top = '-1000px';
            area.style.opacity = '0';
            doc.body.appendChild(area);
            area.select();
            copied = !!(doc.execCommand && doc.execCommand('copy'));
            doc.body.removeChild(area);
          } catch (e2) { copied = false; }
        }
        diag.copied = copied ? true : 'copy failed';
        if (!copied && window.console) console.warn('[GT3RaceEvents] clipboard unavailable');
      };
      function onWindowError(event) {
        var text = (event && (event.message || (event.error && event.error.message))) || 'unknown script error';
        recordError(text);
        if (scope.$evalAsync) scope.$evalAsync(function () { /* digest the drawer */ });
      }
      function onKey(event) {
        var key = event && (event.key || event.keyCode);
        if (!scope.diagOpen || (key !== 'Escape' && key !== 'Esc' && key !== 27)) return;
        scope.diagOpen = false;
        if (scope.$applyAsync) scope.$applyAsync();
        else if (scope.$evalAsync) scope.$evalAsync();
      }
      if (window.addEventListener) {
        window.addEventListener('error', onWindowError);
        window.addEventListener('keydown', onKey);
      }
      refreshLink();

      /* formatting */
      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function pad(n, w) { n = String(n); while (n.length < w) n = '0' + n; return n; }
      function fmtLap(sec) {
        if (!isNum(sec) || sec <= 0) return '--:--.---';
        var m = Math.floor(sec / 60), s = sec - m * 60;
        return m + ':' + (s < 10 ? '0' : '') + s.toFixed(3);
      }
      function carTag(c) { return c ? (c.no != null ? '#' + c.no + ' ' : '') + (c.name || ('CAR ' + (c.no != null ? c.no : c.id))) : ''; }

      /* -------- track briefing and sector-map geometry --------
         The outline is the same 200x200 path the track-map app draws; the
         elevation strip is the surveyed spline's z at 80 stations. Facts are
         measured (length, width, climb) except the surface label, which is
         authored because the surface model carries width, not composition. */
      var TRACK = GT3_TRACK;
      scope.track = TRACK;
      scope.trackFacts = {
        length: (TRACK.lengthM / 1000).toFixed(2) + ' km',
        width: TRACK.widthM + ' m',
        climb: TRACK.climbM + ' m',
        range: Math.round(Math.min.apply(null, TRACK.elevation)) + '\u2013' +
          Math.round(Math.max.apply(null, TRACK.elevation)) + ' m',
        sections: TRACK.sections
      };
      function elevationProfile(values) {
        var min = Math.min.apply(null, values), max = Math.max.apply(null, values);
        var span = max - min || 1, points = [];
        for (var i = 0; i < values.length; i++) {
          var x = i * 100 / (values.length - 1);
          var y = 36 - (values[i] - min) / span * 32;
          points.push((Math.round(x * 10) / 10) + ' ' + (Math.round(y * 10) / 10));
        }
        return 'M0 40 L' + points.join(' L') + ' L100 40 Z';
      }
      scope.trackProfile = elevationProfile(TRACK.elevation);

      /* frame scaling (design = 1080p) */
      var lastCompact = null;
      function reportViewport(h) {
        var compact = h < 1000;
        if (compact === lastCompact) return;
        lastCompact = compact;
        emit("if extensions.gt3RaceControl and extensions.gt3RaceControl.setCompactLayout then extensions.gt3RaceControl.setCompactLayout(" +
          (compact ? 'true' : 'false') + ") end");
      }
      var frameSize = {w: 0, h: 0};
      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || window.innerHeight || 1080;
        var w = el.clientWidth || window.innerWidth || 1920;
        // Measuring forces layout: skip the reflow unless the frame changed.
        if (w === frameSize.w && h === frameSize.h && hud.frame.width) return;
        frameSize.w = w;
        frameSize.h = h;
        var s = Math.max(0.55, Math.min(2.2, h / 1080));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
        reportViewport(h);
      }

      /* wipes / finish / intro */
      var wipeSeq = 0, wipeQueue = [], wipeBusy = false;
      function nextWipe() {
        if (wipeBusy || !wipeQueue.length) return;
        wipeBusy = true;
        var w = wipeQueue.shift();
        w.seq = ++wipeSeq;
        hud.wipes = [w];
        scheduleUi(function () {
          hud.wipes = [];
          scheduleUi(function () { wipeBusy = false; nextWipe(); }, 120);
        }, WIPE_MS);
      }
      function wipe(w) {
        if (wipeQueue.length >= 3) wipeQueue.shift();
        wipeQueue.push(w);
        nextWipe();
      }
      var finishTimer = null;
      function showFinish(data) {
        hud.finish = data;
        cancelUiTimeout(finishTimer);
        finishTimer = scheduleUi(function () { scope.dismissFinish(); }, 12000);
      }
      scope.dismissFinish = function () {
        cancelUiTimeout(finishTimer); finishTimer = null; hud.finish = null;
        if (scope.session && scope.session.phase === 'FINISHED') sendSession('returnToGarage', []);
      };
      var introTimer = null;
      function playIntro() {
        hud.intro = {
          kicker: 'RACE CONTROL \u00B7 LIVE',
          title: hud.trackName,
          sub: [hud.series, hud.raceName, isNum(hud.laps) ? hud.laps + ' LAPS' : null, hud.total > 1 ? hud.total + ' CARS' : null]
            .filter(Boolean).join(' \u00B7 '),
          num: pad(String(hud.raceName).replace(/\D+/g, '') || '1', 2)
        };
        cancelUiTimeout(introTimer);
        introTimer = scheduleUi(function () { hud.intro = null; }, 3400);
      }
      scope.replayIntro = function () { playIntro(); };

      /* payload handling */
      var prev = {pos: null, order: null, lap: null, flag: null, flTime: null, finished: false, state: null,
                  finishShown: false, lastPosWipe: 0, hadFeed: false, blueLap: null};

      // guihooks broadcasts ONE payload object to every app on the bus, so a
      // listener that annotates a standing would corrupt the other panels.
      // Always work on shallow copies of the rows, never on the payload itself.
      // The overlay only reads position, identity, lap state and flags, so copy
      // just those fields. A generic clone of every row costs milliseconds per
      // broadcast on a slow machine.
      function copyRow(c) {
        return {
          id: c.id, pos: c.pos, no: c.no, name: c.name, isPlayer: c.isPlayer,
          lap: c.lap, gap: c.gap, interval: c.interval,
          lastLap: c.lastLap, bestLap: c.bestLap, bestLapNo: c.bestLapNo,
          totalTime: c.totalTime, finished: c.finished, dq: c.dq, dnf: c.dnf,
          inPit: c.inPit, blueFlag: c.blueFlag
        };
      }
      function normField(list) {
        var arr = Array.isArray(list) ? list : Object.keys(list || {}).map(function (k) { return list[k]; });
        var out = [];
        for (var i = 0; i < arr.length; i++) {
          var c = arr[i];
          if (!c || c.id == null) continue;
          out.push(copyRow(c));
        }
        out.sort(function (a, b) { return (isNum(a.pos) ? a.pos : 1e9) - (isNum(b.pos) ? b.pos : 1e9); });
        return out;
      }

      function detectPosition(field, live) {
        hud.total = hud.sessionCars || hud.total;
        var meIdx = -1;
        field.forEach(function (c, i) { if (c.isMe && meIdx < 0) meIdx = i; });
        hud.me = meIdx >= 0 ? field[meIdx] : null;
        if (!hud.me) { prev.pos = null; prev.order = field.map(function (c) { return c.id; }); return; }
        var pos = meIdx + 1;
        var order = field.map(function (c) { return c.id; });
        if (prev.pos != null && pos !== prev.pos && prev.order) {
          var gain = pos < prev.pos, oldIdx = prev.pos - 1, newIdx = pos - 1;
          var crossed = gain ? prev.order.slice(newIdx, oldIdx) : prev.order.slice(oldIdx + 1, newIdx + 1);
          var other = null;
          field.forEach(function (c) { if (!other && crossed.indexOf(c.id) >= 0) other = c; });
          var now = Date.now();
          if (live && now - prev.lastPosWipe > 2500) {
            prev.lastPosWipe = now;
            wipe({kind: 'pos', oldPos: prev.pos, newPos: pos, gain: gain,
                  verdict: gain ? 'GAINED' : 'LOST',
                  sub: other ? carTag(other).toUpperCase() + (gain ? ' PASSED' : ' PASSED YOU') : ''});
          }
        }
        prev.pos = pos;
        prev.order = order;

        // blue flag: the player is about to be lapped by the leader
        // The leader (P1) never gets a blue flag; it needs a real position > 1.
        var leaderLap = field[0] && isNum(field[0].lap) ? field[0].lap : null;
        var isBlue = (hud.me.blueFlag === true) || (pos > 1 && isNum(hud.me.lap) && hud.me.lap > 1 && leaderLap != null && leaderLap - hud.me.lap >= 1);
        if (live && pos > 1 && isBlue && prev.blueLap !== hud.me.lap) {
          prev.blueLap = hud.me.lap;
          wipe({kind: 'flag', color: 'blue', tag: 'BLUE FLAG', main: 'LET THE LEADER THROUGH', sub: 'LAPPED TRAFFIC \u00B7 HOLD YOUR LINE'});
        }
      }

      function applyFastestLap(data, field, live) {
        var fl = null;
        if (data.fastestLap && isNum(data.fastestLap.time)) {
          var who = null;
          field.forEach(function (c) { if (c.id === data.fastestLap.id) who = c; });
          fl = {id: data.fastestLap.id, time: data.fastestLap.time, who: data.fastestLap.name ? ((data.fastestLap.no != null ? '#' + data.fastestLap.no + ' ' : '') + data.fastestLap.name) : carTag(who),
                lap: data.fastestLap.lap};
        } else {
          var best = null;
          field.forEach(function (c) { if (isNum(c.bestLap) && c.bestLap > 0 && (!best || c.bestLap < best.bestLap)) best = c; });
          if (best) fl = {id: best.id, time: best.bestLap, who: carTag(best), lap: best.bestLapNo};
        }
        if (fl) {
          fl.who = String(fl.who || '').toUpperCase();
          if (prev.flTime != null && fl.time < prev.flTime - 0.0005 && live) {
            wipe({kind: 'fl', time: fmtLap(fl.time), who: fl.who, sub: 'SESSION BEST' + (isNum(fl.lap) ? ' \u00B7 LAP ' + fl.lap : '')});
          }
          prev.flTime = fl.time;
        }
        hud.fl = fl;
      }

      // Explicit null checks: 0 is a valid published time and must not fall through.
      function finishTimeOf(data, s, me) {
        if (s.finishTime != null) return s.finishTime;
        if (data.player && data.player.totalTime != null) return data.player.totalTime;
        if (s.sessionTime != null) return s.sessionTime;
        if (me && me.totalTime != null) return me.totalTime;
        return null;
      }

      function applySession(data, field) {
        var s = data.session || {};
        if (s.track) hud.trackName = String(s.track).toUpperCase();
        if (s.series) hud.series = String(s.series).toUpperCase();
        if (s.name) hud.raceName = String(s.name).toUpperCase();
        hud.sessionCars = isNum(s.cars) ? s.cars : null;
        var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
        var state = s.state || (finished ? 'finished' : (s.green === false ? 'grid' : 'racing'));
        var live = state === 'racing';
        var lap = isNum(s.lap) ? s.lap : null, laps = isNum(s.laps) ? s.laps : null;
        hud.laps = laps; hud.lap = lap;
        hud.live = live;

        // intro: grid -> racing, or first sight of a young race
        if (!s.rollingStart && (!prev.hadFeed ? (live && isNum(s.sessionTime) && s.sessionTime < 15) : (prev.state === 'grid' && live))) playIntro(s);

        // final lap wipe
        if (live && laps && lap === laps && prev.lap != null && lap > prev.lap && laps > 1) {
          wipe({kind: 'final', tag: 'LAP ' + laps + ' / ' + laps});
        }
        prev.lap = lap;

        // flags: green only wipes when leaving an existing non-green flag,
        // never on the first payload of a session.
        var flag = (data.flags && data.flags.session) || (finished ? 'cheq' : (live ? 'green' : null));
        if (flag && flag !== prev.flag) {
          var f = data.flags || {};
          if (flag === 'yellow') wipe({kind: 'flag', color: 'yellow', tag: 'YELLOW FLAG', main: f.sector != null ? 'SECTOR ' + f.sector : 'CAUTION', sub: String(f.text || 'INCIDENT ON TRACK').toUpperCase()});
          else if (flag === 'red') wipe({kind: 'flag', color: 'red', tag: 'RED FLAG', main: 'SESSION STOPPED', sub: String(f.text || 'RETURN TO PITS').toUpperCase()});
          else if (flag === 'green' && prev.flag != null && prev.flag !== 'green' && prev.flag !== 'cheq') {
            wipe({kind: 'flag', color: 'green', tag: 'GREEN FLAG', main: 'TRACK CLEAR', sub: 'RACING RESUMES'});
          }
          prev.flag = flag;
        }
        hud.flag = flag || 'green';

        // finish card: once per session, cleared when the session restarts
        if (finished && !prev.finishShown) {
          var me = null;
          for (var fi = 0; fi < field.length; fi++) if (field[fi].isMe) { me = field[fi]; break; }
          if (!me) me = hud.me;
          showFinish({
            title: me && me.dq ? "DISQUALIFIED" : (me && me.dnf ? "DID NOT FINISH" : "FINISH"),
            pos: me && !me.dnf ? (me.index != null ? me.index + 1 : me.pos) : null,
            total: hud.sessionCars || hud.total || null,
            driver: me ? carTag(me).toUpperCase() : '',
            best: me && isNum(me.bestLap) ? fmtLap(me.bestLap) : (hud.fl ? fmtLap(hud.fl.time) : fmtLap(null)),
            last: me && isNum(me.lastLap) ? fmtLap(me.lastLap) : fmtLap(null),
            totalTime: fmtLap(me && me.dnf ? null : finishTimeOf(data, s, me)),
            laps: laps != null ? laps : (lap != null ? lap : DASH),
            sub: hud.trackName + ' \u00B7 ' + hud.raceName + ' \u00B7 ' + hud.series
          });
          prev.finishShown = true;
        }
        if (!finished && (prev.finished || state === 'grid' || state === 'racing')) {
          hud.finish = null;
          prev.finishShown = false;
        }
        prev.finished = finished;
        prev.state = state;
        return live;
      }

      scope.setupGroups = [
        {name: 'Fuel & brakes', fields: [
          {key: 'fuel', label: 'Fuel', unit: ' L', min: 1, max: 120, def: 40, kind: 'volume'},
          {key: 'bias', label: 'Front brake bias', unit: '%', min: 50, max: 68, def: 60}
        ]},
        {name: 'Driver aids', fields: [
          {key: 'tc', label: 'Traction control', min: 0, max: 10, def: 7},
          {key: 'abs', label: 'ABS', min: 0, max: 12, def: 3}
        ]},
        {name: 'Cold tire pressures', fields: [
          {key: 'frontPressure', label: 'Front', unit: ' psi', min: 18, max: 36, def: 29, kind: 'pressure'},
          {key: 'rearPressure', label: 'Rear', unit: ' psi', min: 18, max: 36, def: 29, kind: 'pressure'}
        ]},
        {name: 'Aero', fields: [
          {key: 'wing', label: 'Rear wing', unit: '\u00B0', min: 2, max: 12, def: 8}
        ]}
      ];
      scope.setupFields = [];
      scope.setupGroups.forEach(function (group) {
        group.fields.forEach(function (field) { scope.setupFields.push(field); });
      });
      /* Tyres belong to Kagoni's Tyre Simulation. The garage names the compound
         and the launch preheat and the engine writes them through KTS's own
         setters; this state mirrors the payload so the card and the tyre menu
         agree. `preheatTemp === null` means the per-wheel default target. */
      scope.tyres = {
        available: false,
        compound: 'medium',
        preheatMode: 'soaked',
        preheatTemp: null,
        compounds: [
          {id: 'supersoft', short: 'SS', label: 'Super soft'},
          {id: 'soft', short: 'S', label: 'Soft'},
          {id: 'medium', short: 'M', label: 'Medium'},
          {id: 'hard', short: 'H', label: 'Hard'}
        ],
        preheats: [
          {id: 'quick', short: 'Quick', label: 'Quick preheat, surface only'},
          {id: 'soaked', short: 'Soaked', label: 'Soaked, tyre warmers'},
          {id: 'cold', short: 'Cold', label: 'Cold tyres, no preheat'}
        ]
      };
      scope.compoundLabel = function (id) {
        var list = scope.tyres.compounds;
        for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i].label;
        return id ? String(id) : '';
      };
      /* Compound colours follow the slick ladder the tyre menu uses, so the dot
         on a button and the tyre on the schematic read the same at a glance. */
      scope.compoundTone = function (id) { return 'ty-' + (id || 'none'); };
      scope.preheatLabel = function () {
        var mode = scope.tyres.preheatMode, list = scope.tyres.preheats;
        for (var i = 0; i < list.length; i++) if (list[i].id === mode) mode = list[i].short;
        var temp = scope.tyres.preheatTemp;
        return temp == null ? mode + ' \u00B7 auto' : mode + ' \u00B7 ' + temp + ' \u00B0C';
      };
      function applyTyres(tyres) {
        if (!tyres || typeof tyres !== 'object') return;
        scope.tyres.available = tyres.available === true;
        if (tyres.compound) scope.tyres.compound = String(tyres.compound);
        if (tyres.preheatMode) scope.tyres.preheatMode = String(tyres.preheatMode);
        scope.tyres.preheatTemp = tyres.preheatTemp == null ? null : Number(tyres.preheatTemp);
      }
      // One field per click. Re-sending the untouched fields would let a
      // preheat click write the compound the card has not read back yet.
      function sendPreheatTemp(value) {
        sendSession('setPreheatTemp', [value == null ? 'auto' : Math.round(Number(value))]);
      }
      scope.setTyreCompound = function (id) {
        if (!scope.tyres.available || (scope.session && scope.session.waiting)) return;
        for (var i = 0; i < scope.tyres.compounds.length; i++) {
          if (scope.tyres.compounds[i].id !== id) continue;
          scope.tyres.compound = id;
          sendSession('setCompound', [String(id)]);
          return;
        }
      };
      scope.setTyrePreheat = function (mode) {
        if (!scope.tyres.available || (scope.session && scope.session.waiting)) return;
        for (var i = 0; i < scope.tyres.preheats.length; i++) {
          if (scope.tyres.preheats[i].id !== mode) continue;
          scope.tyres.preheatMode = mode;
          sendSession('setPreheatMode', [String(mode)]);
          return;
        }
      };
      scope.clearPreheatTemp = function () {
        if (!scope.tyres.available || (scope.session && scope.session.waiting)) return;
        scope.tyres.preheatTemp = null;
        sendPreheatTemp(null);
      };
      scope.stepPreheatTemp = function (delta) {
        if (!scope.tyres.available || (scope.session && scope.session.waiting)) return;
        var base = scope.tyres.preheatTemp == null ? 105 : Number(scope.tyres.preheatTemp);
        if (!isFinite(base)) base = 105;
        scope.tyres.preheatTemp = Math.max(60, Math.min(200, Math.round(base) + delta));
        sendPreheatTemp(scope.tyres.preheatTemp);
      };
      scope.gantryLamps = [1, 2, 3, 4, 5];
      scope.garage = {setup: null, slot: null, slots: [], gridSize: 0};
      scope.eventLapOptions = [1, 2, 3, 5];
      scope.opponentCountOptions = [1, 3, 6, 9, 12];
      scope.aiSkillOptions = ['club', 'sport', 'pro'];
      scope.raceDiagnostics = false;
      scope.eventForm = {eventFormat: 'race', raceLaps: 5, raceLapsBeforeQualifying: 5, opponentCount: 3, aiSkill: 'pro'};
      scope.eventFormDirty = false;
      scope.eventApplyPending = false;
      var eventApplyTimer = null;
      function clearEventApplyPending() {
        scope.eventApplyPending = false;
        if (eventApplyTimer) { cancelUiTimeout(eventApplyTimer); eventApplyTimer = null; }
      }
      var body = element[0].ownerDocument && element[0].ownerDocument.body;
      function setHudStage(garage, formation) {
        if (!body) return;
        body.classList.toggle('gt3-garage-preview', garage);
        body.classList.toggle('gt3-formation-preview', formation);
      }
      function sendSession(method, args) {
        var token = scope.session && scope.session.token;
        if (!Number.isInteger(token)) return;
        var list = [token];
        for (var i = 0; i < args.length; i++) {
          var value = args[i];
          // Strings must arrive as Lua strings (JSON quoting), numbers and
          // booleans as literals.
          list.push(typeof value === 'string' ? JSON.stringify(value) : value);
        }
        emit('extensions.gt3SessionFlow.' + method + '(' + list.join(',') + ')');
      }
      // The weekend overlay keeps its draft while garage snapshots refresh.
      var wk=scope.wk={formats:[['race','Single race'],['series','Championship'],['career','Career']],page:'event',open:false,live:{},career:['Club sprint','Regional GT','Mixed endurance','Works team'],
        weather:[['fixed','Mission sky'],['sunny','Clear'],['cloudy','Cloudy'],['lightRain','Drizzle'],['rainy','Rain'],['stormy','Storm'],['cycle','Changing weather']],
        channels:[['Speed','km/h',4],['Throttle','%',5],['Brake','%',6],['Steering','',7],['Gear','',8],['Tyres','°C',9],['Impact','',10]],
        labels:{green:'Green',yellow:'Local yellow',blue:'Blue flag',red:'Red • stop',fcy:'Full-course yellow',chequered:'Chequered'}};
      var replayTimer=null;
      function pauseReplay(){
        if(replayTimer!==null){window.clearInterval(replayTimer);replayTimer=null;}
        wk.playing=false;
      }
      scope.$on('$destroy',pauseReplay);
      scope.$on('GT3WeekendLive',function(_,v){scope.$evalAsync(function(){wk.live=v||{};});});
      wk.openPage=function(page){
        pauseReplay();
        if(!wk.open){wk.form=angular.copy(wk.data.options);wk.confirm=false;wk.saved=false;}
        wk.page=page;wk.open=true;
      };
      wk.close=function(){pauseReplay();wk.open=false;wk.confirm=false;};
      wk.save=function(start){
        var f=wk.form;
        if(start && wk.data.rounds && !wk.confirm){wk.confirm=true;return;}
        sendSession('weekendSettings',[start?'new':'apply',f.format,!!f.classes,!!f.adaptive,!!f.record,f.weather,
          Number(f.hour)||0,Number(f.minutes)||0,Number(f.rounds)||1,Number(f.drops)||0,String(f.points||'').replace(/[^0-9,]/g,''),Number(f.tier)||1]);
        wk.confirm=false;wk.saved=true;
      };
      wk.time=function(t){
        t=Math.max(0,Math.floor(Number(t)||0));
        return Math.floor(t/60)+':'+('0'+t%60).slice(-2);
      };
      wk.weatherName=function(name){
        for(var j=0;j<wk.weather.length;j++)if(wk.weather[j][0]===name)return wk.weather[j][1];
        return name;
      };
      wk.pick=function(index){
        pauseReplay();
        wk.index=index;wk.entry=wk.data.replays[index];wk.sample=0;wk.rate=1;wk.frames=[];wk.car=0;
        wk.current=null;wk.channel=0;wk.camera='Circuit';wk.error=null;wk.path='';wk.chart='';
        wk.request=1;sendSession('replayChunk',[index+1,1,false]);
      };
      wk.exportCsv=function(){if(wk.entry)sendSession('replayChunk',[wk.index+1,1,true]);};
      function driverRow(frame,id){
        if(!frame || !frame.cars)return null;
        for(var i=0;i<frame.cars.length;i++)if(frame.cars[i][0]===id)return frame.cars[i];
        return null;
      }
      function mapPoint(row){return {x:(row[1]-wk.originX)*wk.zoom+200,y:115-(row[2]-wk.originY)*wk.zoom};}
      wk.seek=function(){
        var f=wk.frames[+wk.sample];
        if(!f)return;
        wk.current=f;wk.dots=[];wk.selected=driverRow(f,wk.entry.drivers[+wk.car].id);
        if(!wk.selected)return;
        var centre=mapPoint(wk.selected),scale=wk.camera==='Follow'?6:1;
        wk.view=scale>1?'translate('+(200-scale*centre.x)+' '+(115-scale*centre.y)+') scale('+scale+')':'translate(0 0)';
        f.cars.forEach(function(r){
          var pt=mapPoint(r);pt.id=r[0];pt.chosen=r===wk.selected;
          pt.size=(pt.chosen?4:2.5)/scale;wk.dots.push(pt);
        });
        wk.lineX=400*wk.sample/Math.max(1,wk.frames.length-1);
        var ch=wk.channels[+wk.channel],v=wk.selected[ch[2]];
        wk.readout=v===''?'Unavailable':(ch[1]==='%'?Math.round(v*100):Math.round(v*100)/100)+' '+ch[1];
      };
      wk.draw=function(){
        if(!wk.entry || !wk.frames || !wk.frames.length)return;
        var id=wk.entry.drivers[+wk.car].id,col=wk.channels[+wk.channel][2];
        var values=[],x0=Infinity,x1=-Infinity,y0=Infinity,y1=-Infinity,high=0,low=0;
        wk.frames.forEach(function(f,i){
          var r=driverRow(f,id);if(!r)return;
          x0=Math.min(x0,r[1]);x1=Math.max(x1,r[1]);y0=Math.min(y0,r[2]);y1=Math.max(y1,r[2]);
          if(r[col]!==''){values.push([i,r[col]]);high=Math.max(high,r[col]);low=Math.min(low,r[col]);}
        });
        wk.originX=(x0+x1)/2;wk.originY=(y0+y1)/2;wk.zoom=Math.min(376/Math.max(1,x1-x0),210/Math.max(1,y1-y0));
        var path=[],trace=[],step=Math.max(1,Math.floor(wk.frames.length/1800));
        for(var i=0;i<wk.frames.length;i+=step){
          var r=driverRow(wk.frames[i],id);if(!r)continue;
          var p=mapPoint(r);path.push(p.x.toFixed(2)+','+p.y.toFixed(2));
        }
        for(var j=0;j<values.length;j+=step){
          trace.push((400*values[j][0]/Math.max(1,wk.frames.length-1)).toFixed(1)+','+(59-56*(values[j][1]-low)/Math.max(.001,high-low)).toFixed(1));
        }
        wk.path=path.join(' ');wk.chart=trace.join(' ');wk.seek();
      };
      scope.$on('GT3ReplayChunk',function(_,payload){
        if(!wk.entry || !payload || payload.id!==wk.entry.id || payload.n!==wk.request)return;
        scope.$evalAsync(function(){
          if(!payload.frames || !payload.frames.length){wk.error='Recording segment unavailable';return;}
          wk.frames=wk.frames.concat(payload.frames);
          if(payload.n<wk.entry.chunks){wk.request++;sendSession('replayChunk',[wk.index+1,wk.request,false]);}
          else {wk.request=null;wk.draw();}
        });
      });
      wk.play=function(){
        if(wk.playing){pauseReplay();return;}
        if(!wk.current)return;
        if(wk.sample>=wk.frames.length-1)wk.sample=0;
        wk.playing=true;
        var t=wk.frames[wk.sample].t,stamp=Date.now();
        replayTimer=window.setInterval(function(){
          var n=Date.now();t+=(n-stamp)/1000*(+wk.rate||1);stamp=n;
          scope.$evalAsync(function(){
            while(wk.sample<wk.frames.length-1 && wk.frames[+wk.sample+1].t<=t)wk.sample=+wk.sample+1;
            wk.seek();if(wk.sample>=wk.frames.length-1)pauseReplay();
          });
        },90);
      };
      wk.scrub=function(){pauseReplay();wk.seek();};

      var pitDraft = {litres:20,compound:'medium',repair:true};
      scope.pitDraft = pitDraft;
      scope.pitOpen = false;
      scope.pitCompounds = ['supersoft','soft','medium','hard'];
      scope.pitFuel = function (delta) {
        pitDraft.litres = Math.max(0, Math.min(100, pitDraft.litres + delta));
      };
      scope.pitRoom = function () {
        var p=scope.pitState;
        return p && p.capacity>0 && p.fuel!=null ? Math.max(0,p.capacity-p.fuel) : 100;
      };
      scope.pitEstimate = function () {
        var damage=(scope.pitState || {}).damage || 0;
        return 25+Math.max(Math.min(pitDraft.litres,scope.pitRoom())*.2,
          pitDraft.repair ? Math.max(0,Math.min(14,(damage-5)/55)) : 0);
      };
      // The staging area edits the complete stop list. No changes reach
      // race control until Save. Each lap owns its own tyre and fuel choices.
      function openSchedule(){
        var live=scope.pitState||{}, s=scope.session, stops=live.pitStops||s.pitStops||[];
        var laps=Number(live.laps||(s.intent && s.intent.raceLaps)||1), first=Number(live.lap||1);
        var p=scope.stints={laps:laps,first:first,selected:0,list:[],live:!!scope.pitState};
        for(var lap=first;lap<laps;lap++) {
          var plan=null;
          for(var j=0;j<stops.length;j++)if(stops[j].lap===lap)plan=stops[j];
          var row={lap:lap,active:!!plan,litres:plan?plan.litres:pitDraft.litres,
            compound:plan?plan.compound:pitDraft.compound,repair:plan?plan.repair:pitDraft.repair};
          p.list.push(row);
          if(plan && !p.selected)p.selected=lap;
        }
        if(!p.live && scope.eventForm && scope.eventForm.raceLaps!==laps)p.rebuild=true;
        if(p.selected)scope.editStop(p.selected);
      }
      function commitDraft(){
        var p=scope.stints, row=p && p.list[p.selected-p.first];
        if(!row)return;
        row.litres=pitDraft.litres;row.compound=pitDraft.compound;row.repair=pitDraft.repair;
      }
      scope.editStop=function(lap){
        var p=scope.stints;
        if(!p || !p.list[lap-p.first])return;
        if(p.editing)commitDraft();
        var row=p.list[lap-p.first];
        p.selected=lap;p.editing=true;row.active=true;
        pitDraft.litres=row.litres;pitDraft.compound=row.compound;pitDraft.repair=row.repair;
      };
      scope.removeStop=function(){
        var p=scope.stints;if(!p.selected)return;
        p.list[p.selected-p.first].active=false;p.selected=0;p.editing=false;
        for(var i=0;i<p.list.length;i++)if(p.list[i].active){scope.editStop(p.list[i].lap);return;}
      };
      scope.saveStops=function(clear){
        var p=scope.stints;if(!p || p.rebuild)return;
        if(!clear && !p.selected)return;
        if(p.live && scope.pitState && scope.pitState.lap>p.first){
          openSchedule();scope.stints.changed=true;return;
        }
        if(!clear)commitDraft();
        var out=[];
        if(!clear)p.list.forEach(function(row){
          if(row.active)out.push([row.lap,row.litres,row.compound,row.repair?1:0].join(':'));
        });
        sendSession('pitSchedule',[p.laps,out.join(',')]);
        scope.closePitPlan();
      };
      scope.stintForecast=function(){
        var p=scope.stints,s=scope.session,rate=Number(s.fuelRate);
        if(!p||!(rate>0))return '';
        var fuel=p.live?Number(scope.pitState && scope.pitState.fuel):Number(scope.garage && scope.garage.setup && scope.garage.setup.fuel);
        if(!isFinite(fuel))return '';
        var capacity=Number((scope.pitState||{}).capacity||0);
        for(var i=p.first;i<=p.laps;i++){
          fuel-=rate;
          if(fuel<0)return 'Fuel risk on lap '+i+' · add fuel or pit earlier';
          var row=p.list[i-p.first];
          if(row&&row.active){
            fuel+=row.lap===p.selected?pitDraft.litres:row.litres;
            if(capacity>0)fuel=Math.min(fuel,capacity);
          }
        }
        return (p.live?'Full lap allowance · ':'')+'Est. finish '+fuel.toFixed(1)+' L at '+rate.toFixed(1)+' L/lap';
      };
      scope.stopSummary=function(){
        var list=(scope.session||{}).pitStops||[],laps=[];
        for(var i=0;i<list.length;i++)laps.push(list[i].lap);
        return list.length?(list.length===1?'Box lap ':'Box laps ')+laps.join(' / '):'No booked stops';
      };
      scope.pitFuelExact=function(n){
        pitDraft.litres=Math.max(0,Math.min(100,Math.round(n)));
      };

      scope.openPitPlan = function () {
        var plan = (scope.pitState && scope.pitState.plan) || scope.session.pitPlan;
        if (plan) angular.copy(plan, pitDraft);
        else pitDraft.compound = (scope.session.tyres || {}).compound || 'medium';
        openSchedule();
        scope.pitOpen = true;
      };
      scope.closePitPlan=function () { scope.pitOpen=false; };
      scope.submitPit = function (request) {
        sendSession('pitPlan',[request,pitDraft.litres,pitDraft.compound,pitDraft.repair]);
        scope.closePitPlan();
      };
      function pitDisplay(p) {
        var lane=p.phase==='LANE', d=p.distance, speed=p.kmh || 0;
        var a=Math.abs(p.right || 0), side=p.right>0?'right':'left';
        var exit=p.phase==='EXIT' || (lane && !p.requested);
        var v={tone:'cyan',title:'Box this lap',note:'Stay right at pit entry',metric:'01',unit:'BOX'};
        function show(tone,title,note,metric,unit) {
          v.tone=tone;v.title=title;v.note=note;v.metric=metric;v.unit=unit;
        }
        function metres(n) {return Math.max(0,n||0).toFixed(n<10?1:0);}
        v.service=p.phase==='SERVICE' || p.phase==='RELEASE';
        v.stopGo=p.penalty>0 && p.stopGo>=-3 && p.stopGo<48 && !v.service;
        v.near=lane && p.requested && d<32;
         v.offset=a<.10?'Centred':(p.right>0?'Right ':'Left ')+a.toFixed(1)+' m';
          v.fast=p.limit && speed>(p.limitKmh||50);
        v.speed=Math.round(speed);
        v.yaw=Math.max(-35,Math.min(35,p.yawDeg||0));
        var tilt=Math.abs(v.yaw)*Math.PI/180;
        var room=49-24*Math.cos(tilt)-44*Math.sin(tilt);
        v.alignX=Math.max(-room,Math.min(room,-(p.right||0)*12));
        v.alignY=Math.max(-20,Math.min(20,(d||0)*3));
        v.guide=Math.max(0,Math.min(1,1-(d||0)/32));
        var t=p.tasks,elapsed=p.elapsed||0;
        if (t && v.service) {
          v.percent=Math.max(0,Math.min(100,elapsed/t.duration*100));
          var tyreEnd=t.liftSec+t.tyreSec, workEnd=t.duration-t.inspectSec;
          function job(title,start,end,ok) {
            var done=elapsed>=end;
             var percent=done?100:Math.max(0,Math.min(100,100*(elapsed-start)/Math.max(.01,end-start)));
              return {title:title,percent:percent,done:done,failed:done && ok===false,active:!done && elapsed>=start,
              value:done?(ok===false?'Check':'Done'):((end-Math.max(elapsed,start)).toFixed(1)+' s')};
          }
          v.jobs=[job('Air jacks',0,t.liftSec,p.jackOK),job(t.compound+' tyres',t.liftSec,tyreEnd,p.tyresOK)];
          if (p.jackM!=null) {
            v.jobs[0].value=(p.jackOK===false?'Check':Math.max(0,Math.round(p.jackM*1000))+' mm');
            v.jobs[0].percent=Math.min(100,Math.max(0,p.jackM/.16*100));
          }
          if (t.fuelL>0) v.jobs.push(job('Fuel  +'+Number(t.fuelL.toFixed(1))+' L',tyreEnd,tyreEnd+t.fuelSec,p.fuelOK));
          if (t.repairSec>0) v.jobs.push(job('Repair',tyreEnd,tyreEnd+t.repairSec,p.repairOK));
          v.jobs.push(job('Final checks',workEnd,t.duration));
          v.wheels=elapsed>=t.liftSec && elapsed<tyreEnd;
           v.tyresDone=elapsed>=tyreEnd;
            // Match the four staggered tool timelines in pitPresentation.lua.
            v.wheel={};
            var sec=elapsed-t.liftSec;
            function cornerState(key,delay){
              var u=sec-delay;
              v.wheel[key]=u<0?'ready':u<1.68?'lock':u<5.35?'out':u<7.45?'lock':'fitted';
            }
            cornerState('fl',.43);cornerState('fr',.25);cornerState('rl',.8);cornerState('rr',.62);
            v.action=sec<0?(p.jackM==null?'Lifting':p.jackM<.01?'Securing':p.jackM>.13?'Raised':'Lifting'):sec<2.1?'Loosen':sec<5.9?'Swap':sec<8.25?'Torque':
              elapsed<tyreEnd?'Check set':elapsed<workEnd?'Service':elapsed<t.duration-3?'Inspect':
              elapsed<t.duration?'Lower':'Hold';
          v.fuelling=t.fuelL>0 && elapsed>=tyreEnd && elapsed<tyreEnd+t.fuelSec;
        }
        if (p.phase==='BLUE') show('blue','Blue flag','Wait before merging',metres(p.toMerge),'M TO HOLD');
        else if (p.phase==='CLEAR') show('green','Merge left','Track clear','GO','PIT OUT');
        else if (p.phase==='RELEASE') show('red','Hold brakes','Traffic in the pit lane',(p.hold||0).toFixed(1),'S HOLD');
        else if (v.service) show('red','Hold brakes',p.task||'Servicing car',Math.max(0,p.remaining||0).toFixed(1),'S LEFT');
        else if (p.phase==='STOP_GO') show('red','Hold brakes','Serving stop-go penalty',p.penalty.toFixed(1),'S LEFT');
        else if (v.stopGo) show('red','Stop-go','Stop at the red line',metres(p.stopGo),'M');
        else if (p.missed || p.interrupted) show('amber',p.missed?'Box missed':'Service interrupted','Continue to pit exit',metres(p.exit),'M TO EXIT');
        else if (exit && p.releaseAge!=null && p.releaseAge<3)
          show('green','Clear to leave',p.confirmed?'Service complete':'Check service readback','GO','RELEASE');
        else if (exit) show('cyan','Pit exit','Stay inside the exit line',metres(p.exit),'M TO LINE');
        else if (lane && p.aligned) show('red','Stop now','On marks · hold the brake','STOP','BOX 01');
        else if (v.near) {
          var correct=a>.36 ? 'Move '+side+' '+a.toFixed(1)+' m' :
            p.heading!=null && p.heading<.997564?'Straighten the car':'Hold your line';
          var brake=d<Math.max(2.6,speed*speed/105+speed*.13);
          show(brake?'red':'amber',brake?'Brake now':correct,brake?correct:'Box 01 · ease forward',metres(d),'M TO BOX');
        } else if (lane) {
          show('cyan','Box 01 on right','Follow the cyan arrows',metres(d),'M TO BOX');
          if (p.toLimit>0) show('amber','Slow to '+(p.limitKmh||50),'Pit speed limit ahead',metres(p.toLimit),'M TO LINE');
        } else if (p.phase==='APPROACH') show('amber','Pit entry right','Brake before the limit line',metres(p.entry),'M TO ENTRY');
        if (v.fast && !v.service && !v.near && !v.stopGo) {
          v.tone='red'; v.title='Slow down';v.note='Pit limit '+(p.limitKmh||50)+' km/h';
        }
        return v;
      }
      scope.pitDisplay=pitDisplay;
      scope.$on('GT3PitState', function (_, data) {
        scope.$evalAsync(function () {
          scope.pitState=data && data.phase ? data : null;
          scope.pitView=scope.pitState ? pitDisplay(data) : null;
          if (!scope.pitState || !data.crew) scope.pitCaption=null;
          if (!scope.pitState || ['TRACK','APPROACH'].indexOf(data.phase)<0) scope.pitOpen=false;
        });
      });
      scope.$on('GT3PitRadio', function (_, call) {
        scope.$evalAsync(function () { scope.pitCaption = call.text; });
      });
      scope.setRaceDiagnostics = function (enabled) {
        scope.raceDiagnostics = enabled === true;
        sendSession('setRaceDiagnostics', [scope.raceDiagnostics]);
      };
      /* Setup changes are coalesced: dragging a slider must not fire dozens of
         engine calls per second, and the 4 Hz garage payload must not steal the
         value from under the driver's finger. */
      var pendingSetup = {}, touchedAt = {}, heldKey = null, flushTimer = null;
      function flushSetup() {
        flushTimer = null;
        for (var key in pendingSetup) {
          if (!Object.prototype.hasOwnProperty.call(pendingSetup, key)) continue;
          sendSession('changeSetup', [key, pendingSetup[key]]);
        }
        pendingSetup = {};
      }
      scope.beginGarageEdit = function (key) { heldKey = key; };
      scope.endGarageEdit = function (key) {
        if (heldKey === key) heldKey = null;
        touchedAt[key] = Date.now() + 1000;
      };
      scope.updateGarageSetup = function (key) {
        var setup = scope.garage.setup || {};
        var value = Math.round(Number(setup[key]));
        if (!Number.isFinite(value)) return;
        var previous = committed[key];
        if (previous != null && previous !== value) noteEdit(key, previous);
        committed[key] = value;
        touchedAt[key] = Date.now() + 1000;
        pendingSetup[key] = value;
        if (!flushTimer) flushTimer = scheduleUi(flushSetup, 90);
      };

      /* Steppers, not sliders: one step per press, and a hold repeats after
         250 ms then every 90 ms. Every step goes through updateGarageSetup, so
         the coalescing, the undo stack and the payload guard above still own
         the value. */
      var stepTimer = null, stepDelay = null, stepField = null, pointerStepped = false;
      function stepOnce(field, direction) {
        var setup = scope.garage.setup;
        if (!field || !setup || (scope.session && scope.session.waiting)) return;
        var current = Number(setup[field.key]);
        if (!isFinite(current)) current = Number(fieldDefault(field));
        if (!isFinite(current)) return;
        var next = Math.max(field.min, Math.min(field.max, Math.round(current) + direction));
        if (next === current) return;
        setup[field.key] = next;
        scope.updateGarageSetup(field.key);
      }
      scope.stepClick = function (field, direction) {
        // A mouse press already stepped on mousedown; the click that follows is
        // that same press, not a second one.
        if (pointerStepped) { pointerStepped = false; return; }
        stepOnce(field, direction);
      };
      scope.stepHold = function (field, direction) {
        if (scope.session && scope.session.waiting) return;
        scope.stepRelease();
        pointerStepped = true;
        stepField = field.key;
        scope.beginGarageEdit(field.key);
        stepOnce(field, direction);
        stepDelay = scheduleUi(function () {
          stepTimer = $interval(function () { stepOnce(field, direction); }, 90);
        }, 250);
      };
      scope.stepRelease = function () {
        if (stepDelay) { cancelUiTimeout(stepDelay); stepDelay = null; }
        if (stepTimer) { $interval.cancel(stepTimer); stepTimer = null; }
        if (stepField) { scope.endGarageEdit(stepField); stepField = null; }
      };
      scope.stepKeydown = function (event, field) {
        if (!event) return;
        if (event.key === 'ArrowRight' || event.key === 'ArrowUp') {
          event.preventDefault(); stepOnce(field, 1);
        } else if (event.key === 'ArrowLeft' || event.key === 'ArrowDown') {
          event.preventDefault(); stepOnce(field, -1);
        } else if (event.key === 'Enter') {
          event.preventDefault(); scope.resetGarageField(field);
        }
      };
      // The first payload of a session is the car's own baseline setup: it is
      // what per-field reset and the Default preset restore.
      var baseline = null, committed = {};
      function applyGarageSetup(setup) {
        if (!setup) return;
        if (!baseline) baseline = angular.copy(setup);
        if (!scope.garage.setup) {
          scope.garage.setup = angular.copy(setup);
          for (var init in setup) if (Object.prototype.hasOwnProperty.call(setup, init)) committed[init] = setup[init];
          return;
        }
        var now = Date.now();
        for (var key in setup) {
          if (!Object.prototype.hasOwnProperty.call(setup, key)) continue;
          if (setup[key] == null) continue;
          if (key === heldKey || (touchedAt[key] || 0) > now) continue;
          if (scope.garage.setup[key] !== setup[key]) {
            scope.garage.setup[key] = setup[key];
            committed[key] = setup[key];
          }
        }
      }
      /* -------- garage: units, presets, per-field reset, readiness --------
         Units are display-only: the payload and every engine call stay in the
         canonical psi / litres. */
      var UNITS_KEY = 'gt3.garage.units', PRESET_KEY = 'gt3.garage.presets';
      var PSI_TO_BAR = 0.0689476, L_TO_GAL = 0.264172;
      var memoryPresets = null;
      var lastEdit = null;

      function readStore(key, fallback) {
        try {
          var raw = window.localStorage.getItem(key);
          if (raw) return JSON.parse(raw);
        } catch (e) { /* CEF origin can block storage; presets stay in memory */ }
        return fallback;
      }
      function writeStore(key, value) {
        try {
          window.localStorage.setItem(key, JSON.stringify(value));
          return true;
        } catch (e) { return false; }
      }
      scope.units = readStore(UNITS_KEY, null) || {pressure: 'psi', volume: 'L'};
      if (scope.units.pressure !== 'bar') scope.units.pressure = 'psi';
      if (scope.units.volume !== 'gal') scope.units.volume = 'L';

      function fieldDefault(field) {
        if (baseline && baseline[field.key] != null) return baseline[field.key];
        return field.def;
      }
      function unitText(field) {
        if (field.kind === 'pressure') return scope.units.pressure === 'bar' ? ' bar' : ' psi';
        if (field.kind === 'volume') return scope.units.volume === 'gal' ? ' gal' : ' L';
        return field.unit || '';
      }
      function displayValue(field, value) {
        var number = Number(value);
        if (!isFinite(number)) return value;
        if (field.kind === 'pressure' && scope.units.pressure === 'bar') return (number * PSI_TO_BAR).toFixed(1);
        if (field.kind === 'volume' && scope.units.volume === 'gal') return (number * L_TO_GAL).toFixed(1);
        return Math.round(number * 10) / 10;
      }
      scope.fieldUnit = unitText;
      scope.fieldValue = function (field) {
        return displayValue(field, scope.garage.setup && scope.garage.setup[field.key]);
      };
      scope.fieldRange = function (field) {
        var def = fieldDefault(field);
        return field.label + ' ' + displayValue(field, field.min) + '\u2013' + displayValue(field, field.max) +
          unitText(field) + (def != null ? ' \u00B7 default ' + displayValue(field, def) + unitText(field) : '');
      };
      scope.togglePressureUnits = function () {
        scope.units.pressure = scope.units.pressure === 'bar' ? 'psi' : 'bar';
        writeStore(UNITS_KEY, scope.units);
      };
      scope.toggleVolumeUnits = function () {
        scope.units.volume = scope.units.volume === 'gal' ? 'L' : 'gal';
        writeStore(UNITS_KEY, scope.units);
      };

      function noteEdit(key, previous) {
        if (previous == null) return;
        lastEdit = {key: key, value: previous};
        scope.lastEdit = lastEdit;
      }
      function setGarageValue(key, value, keepUndo) {
        var setup = scope.garage.setup;
        if (!setup || value == null) return false;
        if (!keepUndo) noteEdit(key, setup[key]);
        setup[key] = value;
        committed[key] = value;
        touchedAt[key] = Date.now() + 1000;
        delete pendingSetup[key];
        sendSession('changeSetup', [key, value]);
        return true;
      }
      scope.undoGarageChange = function () {
        if (!lastEdit) return;
        var key = lastEdit.key, value = lastEdit.value;
        lastEdit = null;
        scope.lastEdit = null;
        setGarageValue(key, value, true);
      };
      scope.resetGarageField = function (field) {
        if (!field || !scope.garage.setup || (scope.session && scope.session.waiting)) return;
        var value = fieldDefault(field);
        if (value == null) return;
        setGarageValue(field.key, value, false);
      };
      scope.fieldKeydown = function (event, field) {
        if (event && (event.key === 'Enter')) {
          event.preventDefault();
          scope.resetGarageField(field);
        }
      };

      function defaultPresetValues() {
        var values = {};
        scope.setupFields.forEach(function (field) {
          var value = fieldDefault(field);
          if (value != null) values[field.key] = value;
        });
        return values;
      }
      function loadCustomPresets() {
        if (memoryPresets) return memoryPresets;
        var stored = readStore(PRESET_KEY, null);
        memoryPresets = Array.isArray(stored) ? stored.filter(function (p) {
          return p && typeof p.name === 'string' && p.values && typeof p.values === 'object';
        }) : [];
        return memoryPresets;
      }
      scope.presets = [];
      scope.presetSelected = 'Default';
      scope.presetSaving = false;
      scope.presetDraft={name:''};
      scope.presetCustom = false;
      scope.presetNote = '';
      function refreshPresetList(keep) {
        var list = [{name: 'Default', values: defaultPresetValues(), builtin: true}];
        loadCustomPresets().forEach(function (p) { list.push({name: p.name, values: p.values, builtin: false}); });
        scope.presets = list;
        var wanted = keep || scope.presetSelected, chosen = null;
        for (var i = 0; i < list.length; i++) if (list[i].name === wanted) chosen = list[i];
        scope.presetSelected = chosen ? wanted : 'Default';
        scope.presetCustom = !!(chosen && !chosen.builtin);
      }
      function currentPreset() {
        var list = scope.presets || [];
        for (var i = 0; i < list.length; i++) if (list[i].name === scope.presetSelected) return list[i];
        return list[0];
      }
      function presetNote(text) {
        scope.presetNote = text;
        scheduleUi(function () { scope.presetNote = ''; }, 2500);
      }
      scope.pickSetup=function(name){
        scope.presetSelected=name;
        scope.applyPreset();
      };
      scope.applyPreset = function () {
        var preset = currentPreset();
        scope.presetCustom = !!preset && preset.builtin !== true;
        if (!preset || !scope.garage.setup || (scope.session && scope.session.waiting)) return;
        loadedPreset = angular.copy(preset.values);
        var changed = 0;
        scope.setupFields.forEach(function (field) {
          var value = preset.values[field.key];
          if (value == null || scope.garage.setup[field.key] === value) return;
          if (setGarageValue(field.key, value, false)) changed++;
        });
        presetNote(changed ? changed + ' value' + (changed === 1 ? '' : 's') + ' applied' : 'Already matches ' + preset.name);
      };
      scope.beginPresetSave = function () {
        scope.presetSaving = true;
        scope.presetDraft={name:''};
      };
      scope.cancelPresetSave = function () {
        scope.presetSaving = false;
        scope.presetDraft={name:''};
      };
      scope.savePreset = function () {
        var name = String(scope.presetDraft.name || '').trim().slice(0, 24);
        if (!name || !scope.garage.setup) return;
        if (name.toLowerCase() === 'default') { presetNote('That name is reserved'); return; }
        var custom = loadCustomPresets().slice(), values = {}, existing = null;
        scope.setupFields.forEach(function (field) { values[field.key] = scope.garage.setup[field.key]; });
        for (var i = 0; i < custom.length; i++) if (custom[i].name === name) existing = custom[i];
        if (existing) existing.values = values;
        else custom.push({name: name, values: values});
        if (custom.length > 12) custom.shift();
        memoryPresets = custom;
        writeStore(PRESET_KEY, custom);
        scope.presetSaving = false;
        scope.presetDraft={name:''};
        refreshPresetList(name);
        presetNote('Saved ' + name);
      };
      scope.deletePreset = function () {
        var name = scope.presetSelected;
        if (!name || name === 'Default') return;
        var custom = loadCustomPresets().filter(function (p) { return p.name !== name; });
        memoryPresets = custom;
        writeStore(PRESET_KEY, custom);
        refreshPresetList('Default');
        presetNote('Deleted ' + name);
      };
      scope.presetKeydown = function (event) {
        if (!event) return;
        if (event.key === 'Enter') { event.preventDefault(); scope.savePreset(); }
        else if (event.key === 'Escape') { event.preventDefault(); scope.cancelPresetSave(); }
      };

      /* Real garage checks. Each row has one state and one reason; the start
         button reads the first bad row, so the button and the list cannot
         disagree. Bay and Camera wait while the setup applies; they are bad
         only after the garage is ready. */
      function updateReadyChecks() {
        var s = scope.session || {};
        var g = scope.garage || {};
        var form = scope.eventForm || {};
        var ready = !!s.ready;
        var wanted = form.eventFormat === 'qualifying' ? 0 : Number(form.opponentCount);
        var live = scope.liveOpponentCount();
        var gridSize = Number(s.gridSize) || 0;
        var slot = Number(g.slot);
        var bay = s.bay || null;
        var tyresOk = !!(s.tyres && s.tyres.available && s.tyres.compound);
        var cameraOk = scope.cameraReady ? scope.cameraReady(s.camera || 'pit') : false;
        var checks = [
          {label: 'Field', state: live == null ? 'wait' : (live === wanted ? 'ok' : 'bad'),
            reason: 'Field ' + (live == null ? '?' : live) + '/' + wanted + ' \u00b7 apply race settings'},
          {label: 'Grid slot', state: gridSize < 1 ? 'wait' : (slot >= 1 && slot <= gridSize ? 'ok' : 'bad'),
            reason: 'Grid slot is outside the field'},
          {label: 'Setup', state: s.error ? 'bad' : (s.waiting ? 'wait' : (ready ? 'ok' : 'wait')),
            reason: s.waiting ? 'Setup is applying' : 'Setup failed'},
          {label: 'Tyres', state: tyresOk ? 'ok' : (ready || s.waiting ? 'bad' : 'wait'),
            reason: 'KTS is not loaded'},
          {label: 'Bay', state: !ready ? 'wait' : (bay && bay.found ? 'ok' : 'bad'),
            reason: 'Bay prefab is missing'},
          {label: 'Camera', state: !ready ? 'wait' : (cameraOk ? 'ok' : 'bad'),
            reason: 'Camera is not ready'},
          {label: 'Diagnostics', state: 'ok', info: s.raceDiagnostics === true ? 'On' : 'Off'}
        ];
        scope.readyChecks = checks;
        scope.readyAll = checks.every(function (c) { return c.state === 'ok'; });
        scope.startBlock = null;
        for (var i = 0; i < checks.length; i++) {
          if (checks[i].state === 'bad') { scope.startBlock = checks[i]; break; }
        }
      }
      scope.bayWarning = function () {
        var s = scope.session || {};
        if (!s.ready) return '';
        if (!s.bay || !s.bay.found) return 'Bay prefab is missing. The start is blocked.';
        if (s.bay.open && s.phase === 'GARAGE_WARMUP') return 'Door is open in the garage.';
        var p = (s.field || []).filter(function (c) { return c && c.player; })[0];
        if (p && p.speed >= 2) return 'Player is moving at ' + p.speed + ' km/h.';
        return '';
      };
      scope.playerParkedText = function () {
        var p = (((scope.session || {}).field) || []).filter(function (c) { return c && c.player; })[0];
        if (!p) return 'Player not in the field';
        return p.speed >= 2 ? 'Player ' + p.speed + ' km/h' : 'Player parked';
      };
      refreshPresetList();

      var warmupSig = '';
      var localSlot = null, localSlotAt = 0;
      scope.selectGarageSlot = function (slot) {
        scope.garage.slot = slot;
        localSlot = slot;
        localSlotAt = Date.now();
        sendSession('selectGrid', [slot]);
      };
      /* Who drives is a session choice, not a build constant: the machine this
         runs on cannot always hold a frame with a human at the wheel. */
      scope.garageDriver = 'human';
      scope.garageRacecraft = 'clean';
      scope.liveOpponentCount = function () {
        var value = scope.session && scope.session.fieldOpponentCount;
        return typeof value === 'number' && isFinite(value) ? Math.max(0, Math.floor(value)) : null;
      };
      // Fills the readiness rows before the first payload arrives. It must run
      // after liveOpponentCount is defined, or the app start throws.
      updateReadyChecks();
      scope.fieldOpponentCountMismatch = function () {
        var expected = scope.eventForm.eventFormat === 'qualifying' ? 0 : Number(scope.eventForm.opponentCount);
        return !!(scope.session && scope.session.ready && scope.liveOpponentCount() != null &&
          scope.liveOpponentCount() !== expected);
      };
      scope.eventSettingsChanged = function () {
        var intent = scope.session && scope.session.intent || {};
        var format = scope.eventForm.eventFormat === 'qualifying' ? 'qualifying' : 'race';
        var requestedLaps = format === 'qualifying' ? 1 : Number(scope.eventForm.raceLaps);
        return format !== (intent.eventFormat || 'race') || requestedLaps !== Number(intent.raceLaps || 5) ||
          scope.eventForm.aiSkill !== (intent.aiSkill || 'pro') || scope.fieldOpponentCountMismatch();
      };
      // Buttons inside ng-repeat run in child scopes. Set the dirty flag on
      // this controller scope so session broadcasts cannot overwrite a click.
      scope.markEventFormDirty = function () {
        scope.eventFormDirty = true;
      };
      scope.selectEventLaps = function (laps) {
        laps = Number(laps);
        if ([1, 2, 3, 5].indexOf(laps) === -1) return;
        scope.eventForm.raceLaps = laps;
        scope.eventForm.raceLapsBeforeQualifying = laps;
        scope.markEventFormDirty();
      };
      scope.selectEventSkill = function (skill) {
        if (['club', 'sport', 'pro'].indexOf(skill) === -1) return;
        scope.eventForm.aiSkill = skill;
        scope.markEventFormDirty();
      };
      scope.selectEventOpponentCount = function (count) {
        count = Number(count);
        if ([1, 3, 6, 9, 12].indexOf(count) === -1) return;
        scope.eventForm.opponentCount = count;
        scope.markEventFormDirty();
      };
      scope.setEventFormat = function (format) {
        if (format !== 'race' && format !== 'qualifying') return;
        if (scope.eventForm.eventFormat === 'race') {
          scope.eventForm.raceLapsBeforeQualifying = Number(scope.eventForm.raceLaps) || 5;
        }
        if (format === 'race' && scope.eventForm.eventFormat === 'qualifying') {
          scope.eventForm.raceLaps = Number(scope.eventForm.raceLapsBeforeQualifying) || 5;
        }
        scope.eventForm.eventFormat = format;
        scope.eventFormDirty = true;
      };
      scope.applyEventSettings = function () {
        if (scope.eventApplyPending || !scope.eventSettingsChanged()) return;
        scope.eventApplyPending = true;
        if (eventApplyTimer) cancelUiTimeout(eventApplyTimer);
        eventApplyTimer = scheduleUi(function () {
          eventApplyTimer = null;
          scope.eventApplyPending = false;
        }, 30000);
        var laps = scope.eventForm.eventFormat === 'qualifying'
          ? Number(scope.eventForm.raceLapsBeforeQualifying) || 5 : Number(scope.eventForm.raceLaps);
        sendSession('applyEventSettings', [laps, Number(scope.eventForm.opponentCount),
          String(scope.eventForm.aiSkill), String(scope.eventForm.eventFormat)]);
      };
      scope.setGarageDriver = function (mode) {
        if (mode !== 'ai' && mode !== 'human') return;
        scope.garageDriver = mode;
        sendSession('setDriverMode', [String(mode)]);
      };
      scope.setGarageRacecraft = function (preset) {
        if (preset !== 'patient' && preset !== 'clean' && preset !== 'assertive') return;
        scope.garageRacecraft = preset;
        sendSession('setRacecraftPreset', [String(preset)]);
      };
      scope.garageRacecraftLabel = function (preset) {
        preset = preset || scope.garageRacecraft;
        return preset === 'patient' ? 'Patient' : preset === 'assertive' ? 'Assertive' : 'Clean';
      };
      scope.driverStyleLabel = function (style) {
        var labels = {attacker: 'Attacker', conservative: 'Conservative', qualifier: 'Qualifier', consistent: 'Consistent'};
        return labels[style] || '';
      };
      scope.garageSkillLabel = function (skill) {
        return skill === 'club' ? 'Club' : skill === 'sport' ? 'Sport' : 'Pro';
      };
      // The roller door lifts in the same tick as the start request, so the
      // sound must start on the click: a later payload would lose the browser
      // gesture and CEF could refuse to play it.
      var bayDoorAudio = null;
      function playBayDoorSound() {
        if (typeof Audio === 'undefined') return;
        try {
          bayDoorAudio = bayDoorAudio || new Audio('/ui/modules/apps/GT3RaceEvents/audio/bay_door.wav');
          bayDoorAudio.volume = 0.55;
          bayDoorAudio.currentTime = 0;
          var played = bayDoorAudio.play();
          if (played && played.catch) played.catch(function () {});
        } catch (e) {}
      }
      scope.startRollingRace = function () {
        if (!scope.session || !scope.session.ready || scope.session.waiting || scope.eventApplyPending || scope.eventSettingsChanged()) return;
        if (flushTimer) cancelUiTimeout(flushTimer);
        flushSetup();
        playBayDoorSound();
        var format = scope.eventForm.eventFormat === 'qualifying' ? 'qualifying' : 'race';
        var laps = format === 'qualifying' ? 1 : Number(scope.eventForm.raceLaps);
        sendSession('startRace', [Number(scope.garage.slot), laps, Number(scope.eventForm.opponentCount),
          String(scope.eventForm.aiSkill), format, Number(scope.eventForm.raceLapsBeforeQualifying)]);
      };

      function dialogOpen() {
        var dialog = resultsDialog();
        return !!(dialog && dialog.open);
      }
      scope.raceAgain = function () {
        if (dialogOpen()) scope.closeResults();
        scope.startRollingRace();
      };
      scope.returnToGarage = function () {
        if (scope.session && scope.session.phase === 'FINISHED' && !scope.session.waiting) {
          sendSession('returnToGarage', []);
        }
      };
      var loadedPreset = null;
      scope.previewOnly = false;
      /* The cockpit is the garage's front door: the card starts closed, and
         the two screens open it as a right-hand drawer. `garageCardFocus`
         names the pane the screen that opened it belongs to. */
      scope.garageCardOpen = false;
      scope.garageCardFocus = 'setup';
      function focusGaragePane() {
        var card = element[0] && element[0].querySelector ? element[0].querySelector('.garage-card') : null;
        if (!card) return;
        var pane = card.querySelector(scope.garageCardFocus === 'session' ? '.gc-brief' : '.gc-sheet');
        if (pane) pane.scrollTop = 0;
      }
      scope.selectGarageTab = function (side) {
        scope.garageCardFocus = side === 'session' ? 'session' : 'setup';
        if (!scope.garageCardOpen) scope.garageCardOpen = true;
        scheduleUi(focusGaragePane, 0);
      };
      scope.openGarageCard = function (side) {
        if (!scope.session || scope.session.phase !== 'GARAGE_WARMUP' || scope.previewOnly) return;
        scope.garageCardFocus = side === 'session' ? 'session' : 'setup';
        scope.garageCardOpen = true;
        scheduleUi(focusGaragePane, 0);
        // The card is built for the wide Pit box: ease back from the cockpit
        // and keep the car clear of the drawer.
        sendSession('setCamera', ['pit']);
      };
      scope.closeGarageCard = function () { scope.garageCardOpen = false; };
      scope.togglePreview = function () {
        scope.garageCardOpen = false;
        scope.previewOnly = !scope.previewOnly;
      };
      scope.followWarmupCar = function (car) { sendSession('followCar', [car.id]); };
      function referenceFor(field) {
        return loadedPreset && loadedPreset[field.key] != null ? loadedPreset[field.key] : fieldDefault(field);
      }
      scope.fieldChanged = function (field) {
        if (!scope.garage.setup) return false;
        var current = Number(scope.garage.setup[field.key]);
        var reference = Number(referenceFor(field));
        // Fuel arrives as a float sum of two tanks; compare what the row shows.
        if (!isFinite(current) || !isFinite(reference)) return false;
        return Math.round(current) !== Math.round(reference);
      };
      scope.fieldComparison = function (field) {
        var line = 'Loaded: ' + displayValue(field, referenceFor(field)) + unitText(field);
        var run = scope.session && scope.session.lastRun;
        if (run && run.setup && run.setup[field.key] != null && run.setup[field.key] !== referenceFor(field)) {
          line += ' / Last run: ' + displayValue(field, run.setup[field.key]) + unitText(field);
        }
        return line;
      };
      scope.undoField = function (field) { setGarageValue(field.key, referenceFor(field), false); };
      scope.fieldRangeShort = function (field) {
        return displayValue(field, field.min) + '\u2013' + displayValue(field, field.max);
      };
      /* A zero sector gap is not a gap: it used to print "+0.000". */
      scope.sectorDelta = function (value) {
        var number = Number(value);
        if (!isFinite(number)) return '';
        return (number < 0 ? '\u2212' : '+') + Math.abs(number).toFixed(3);
      };
      scope.fieldDelta = function (field) {
        var setup = scope.garage.setup;
        if (!setup) return '';
        var current = Number(setup[field.key]), reference = Number(referenceFor(field));
        if (!isFinite(current) || !isFinite(reference)) return '';
        var delta = current - reference;
        if (!delta) return '';
        return (delta > 0 ? '+' : '\u2212') + displayValue(field, Math.abs(delta));
      };
      scope.fuelLaps = function () {
        var rate = scope.session && scope.session.fuelRate;
        var quantity = scope.garage.setup && scope.garage.setup.fuel;
        if (!(rate > 0) || !(quantity > 0)) return null;
        return Math.floor(quantity / rate * 10) / 10;
      };
      scope.diffSummary = function () {
        var parts = [];
        scope.setupFields.forEach(function (field) {
          if (!scope.fieldChanged(field)) return;
          parts.push(field.label + ' ' + displayValue(field, referenceFor(field)) + '\u2192' +
            scope.fieldValue(field) + unitText(field));
        });
        return parts.join(' \u00b7 ');
      };
      scope.fuelRange = function () {
        var rate = scope.session && scope.session.fuelRate;
        var quantity = scope.garage.setup && scope.garage.setup.fuel;
        return rate > 0 && quantity > 0 ? (Math.floor(quantity / rate * 10) / 10).toFixed(1) + ' laps estimated' : 'Range available after 2 measured laps';
      };
      /* The camera rail. Six authored views; the pit box and the showcase
         angles work before the car is ready, the rest wait for it. The target
         chips only appear where a target is the point of the shot. */
      scope.garageCameras = [
        {mode: 'cockpit', label: 'Cockpit', short: 'Cockpit'},
        {mode: 'pit', label: 'Pit box', short: 'Pit'},
        {mode: 'trackside', label: 'Trackside', short: 'Track'},
        {mode: 'chase', label: 'AI chase', short: 'Chase'},
        {mode: 'gantry', label: 'Gantry', short: 'Gantry'},
        {mode: 'frame', label: 'Detail', short: 'Detail'},
        {mode: 'drone', label: 'Drone', short: 'Drone'}
      ];
      scope.garageAngles = [
        {id: 1, short: 'FQ', label: 'Front three-quarter'},
        {id: 2, short: 'RQ', label: 'Rear three-quarter'},
        {id: 3, short: 'Wing', label: 'Rear wing'},
        {id: 4, short: 'Wheel', label: 'Front wheel'}
      ];
      scope.garageAngle = 1;
      var railTimer = null;
      scope.railDim = false;
      scope.wakeRail = function () {
        scope.railDim = false;
        if (railTimer) cancelUiTimeout(railTimer);
        railTimer = scheduleUi(function () { scope.railDim = true; }, 4000);
      };
      scope.cameraReady = function (mode) {
        if (mode === 'pit' || mode === 'frame') return true;
        return !!(scope.session && scope.session.ready);
      };
      scope.cameraHint = function (camera) {
        if (scope.cameraReady(camera.mode)) return camera.label;
        return camera.label + ' \u2014 available once the car is ready';
      };
      scope.setGarageCamera = function (mode) {
        scope.wakeRail();
        sendSession('setCamera', [String(mode)]);
      };
      scope.setGarageAngle = function (angle) {
        scope.wakeRail();
        var value = Math.round(Number(angle));
        if (!Number.isFinite(value) || value < 1 || value > 4) return;
        scope.garageAngle = value;
        sendSession('setCameraAngle', [value]);
      };
      function playerCarId() {
        var field = (scope.session && scope.session.field) || [];
        for (var i = 0; i < field.length; i++) {
          if (field[i] && field[i].player) return field[i].id;
        }
        return scope.session && scope.session.playerId != null ? scope.session.playerId : null;
      }
      scope.targetIsPlayer = function () {
        var id = playerCarId();
        return id != null && Number(scope.session && scope.session.followCar) === Number(id);
      };
      scope.followMe = function () {
        var id = playerCarId();
        if (id == null) return;
        scope.wakeRail();
        sendSession('followCar', [Number(id)]);
      };
      scope.followLeaderCar = function () { scope.wakeRail(); sendSession('followLeader', []); };
      scope.followNextCar = function () { scope.wakeRail(); sendSession('followNext', []); };
      scope.dumpGarageLog = function () { emit('extensions.gt3SessionFlow.dumpLog()'); };
      scope.wakeRail();
      scope.openGarageTuning = function () { sendSession('openTuning', []); };
      scope.resetGarageSetup = function () {
        pendingSetup = {};
        touchedAt = {};
        loadedPreset = null;
        lastEdit = null;
        scope.lastEdit = null;
        scope.presetSelected = 'Default';
        sendSession('resetSetup', []);
      };
      function clearSessionOverlays() {
        cancelUiTimeout(finishTimer); finishTimer = null; hud.finish = null;
        cancelUiTimeout(introTimer); introTimer = null; hud.intro = null;
        wipeQueue.length = 0; hud.wipes = [];
        prev.pos = null; prev.order = null; prev.lap = null; prev.flag = null;
        prev.flTime = null; prev.state = null; prev.finished = false;
        prev.finishShown = false; prev.blueLap = null; prev.hadFeed = false;
      }
      scope.retryRollout = function () { sendSession('retryRollout', []); };
      scope.toggleDriverProfile = function () { sendSession('toggleDriverProfile', []); };
      scope.runLap = fmtLap;
      scope.runResult = function (run) {
        if (!run) return '';
        if (run.dq) return 'Disqualified';
        if (run.dnf) return 'Did not finish';
        if (run.eventFormat === 'qualifying') return run.bestLap ? 'Qualifying lap set' : 'No valid lap';
        if (!run.finishPos) return 'Unfinished';
        return run.gridSlot ? 'P' + run.gridSlot + ' to P' + run.finishPos : 'P' + run.finishPos;
      };
      scope.resultsGap = function (row) {
        if (!isNum(row.gap)) return '\u2014';
        return row.pos === 1 ? 'Leader' : '+' + row.gap.toFixed(3) + ' s';
      };
      function titleReason(reason) {
        if (!reason) return '';
        var text = String(reason).replace(/_/g, ' ');
        return text.charAt(0).toUpperCase() + text.slice(1);
      }
      function buildClassification(run) {
        var rows = (run && run.classification) || [];
        return rows.map(function (row) {
          var out = {
            pos: row.pos, no: row.no, name: row.name, isPlayer: row.isPlayer, ai: row.ai,
            driverStyle: row.driverStyle,
            raceClass: row.raceClass, classPos: row.classPos, penaltySeconds: row.penaltySeconds,
            gap: row.gap, bestLap: row.bestLap, fastest: row.fastest,
            status: row.status, lap: row.lap
          };
          if (isNum(row.pos) && isNum(row.startPos)) {
            var move = row.startPos - row.pos;
            out.moveText = (move > 0 ? '\u25b2' : move < 0 ? '\u25bc' : '=') + (move ? Math.abs(move) : '');
            out.moveCls = move > 0 ? 'gain' : move < 0 ? 'loss' : 'hold';
            out.moveTitle = 'Started P' + row.startPos + ', finished P' + row.pos;
          }
          out.statusText = row.status === 'DNF' && row.reason
            ? 'DNF \u00b7 ' + titleReason(row.reason) : row.status;
          return out;
        });
      }
      scope.classification = [];
      function refreshClassification() {
        scope.classification = buildClassification(scope.session && scope.session.lastRun);
      }
      function sectorValues(sectors) {
        if (!sectors) return [];
        if (Array.isArray(sectors)) return sectors;
        var out = [];
        for (var key in sectors) {
          if (!Object.prototype.hasOwnProperty.call(sectors, key)) continue;
          var index = Number(key);
          if (index > 0) out[index - 1] = sectors[key];
        }
        return out;
      }
      function sectorClass(delta) {
        if (!isNum(delta)) return 'unknown';
        if (delta <= 0.15) return 'close';
        if (delta <= 0.4) return 'mid';
        return 'far';
      }
      scope.sectorMap = [];
      var sectorCache = null;
      function trackMeasure() {
        var svg = element[0].querySelector('.gt3-results .gt3-sector-measure');
        var path = svg && svg.querySelector('.gt3-track-measure');
        if (!path || !path.getTotalLength) return null;
        var total = path.getTotalLength();
        return total > 0 ? {path: path, total: total} : null;
      }
      function buildSectorMap(attempt) {
        var run = scope.session && scope.session.lastRun;
        var measure = trackMeasure();
        if (!measure) {
          if ((attempt || 0) < 4) scheduleUi(function () { buildSectorMap((attempt || 0) + 1); }, 60);
          return;
        }
        var fracs = [0, 1 / 3, 2 / 3, 1];
        var supplied = scope.session && scope.session.sectorFracs;
        if (Array.isArray(supplied) && supplied.length >= 2) {
          fracs = supplied.slice();
          if (fracs[fracs.length - 1] < 1) fracs.push(1);
        }
        var key = fracs.join(',') + '|' + Math.round(measure.total);
        if (!sectorCache || sectorCache.key !== key) {
          var paths = [];
          for (var i = 0; i < fracs.length - 1; i++) {
            var from = fracs[i] * measure.total, to = fracs[i + 1] * measure.total;
            var points = [];
            for (var step = 0; step <= 40; step++) {
              var point = measure.path.getPointAtLength(from + (to - from) * step / 40);
              points.push(point.x.toFixed(1) + ' ' + point.y.toFixed(1));
            }
            paths.push('M' + points.join(' L'));
          }
          sectorCache = {key: key, paths: paths};
        }
        var deltas = sectorValues(run && run.sectors);
        scope.sectorMap = sectorCache.paths.map(function (d, index) {
          return {
            d: d, label: 'S' + (index + 1),
            text: isNum(deltas[index]) ? '+' + deltas[index].toFixed(3) + ' s' : '\u2014',
            cls: sectorClass(deltas[index])
          };
        });
      }
      function setupChanges(runSetup, garageSetup) {
        if (!runSetup || !garageSetup) return '';
        var parts = [];
        scope.setupFields.forEach(function (field) {
          var from = runSetup[field.key], to = garageSetup[field.key];
          if (from == null || to == null || from === to) return;
          parts.push(field.label + ': ' + displayValue(field, from) + unitText(field) +
            ' \u2192 ' + displayValue(field, to) + unitText(field));
        });
        return parts.join(' \u00b7 ');
      }
      function sameRunSetup(a, b) {
        if (!a || !b) return false;
        var aKeys = Object.keys(a).sort(), bKeys = Object.keys(b).sort();
        if (aKeys.length !== bKeys.length) return false;
        for (var i = 0; i < aKeys.length; i++) {
          var key = aKeys[i];
          if (key !== bKeys[i]) return false;
          if (typeof a[key] === 'number' && typeof b[key] === 'number') {
            if (Math.abs(a[key] - b[key]) > 1e-6) return false;
          } else if (a[key] !== b[key]) return false;
        }
        return true;
      }
      function sameBenchmarkConditions(run, previous) {
        if (!run || !previous || !run.track || run.track !== previous.track) return false;
        var runFormat = run.eventFormat || 'race';
        var previousFormat = previous.eventFormat || 'race';
        if (runFormat !== previousFormat || run.driver !== previous.driver) return false;
        if ((run.compound || 'medium') !== (previous.compound || 'medium') ||
            (run.preheatMode || 'off') !== (previous.preheatMode || 'off') ||
            Number(run.preheatTemp || 0) !== Number(previous.preheatTemp || 0)) return false;
        if (!sameRunSetup(run.setup, previous.setup)) return false;
        if (runFormat === 'qualifying') return true;
        return Number(run.raceLaps) === Number(previous.raceLaps) &&
          Number(run.opponentCount) === Number(previous.opponentCount) &&
          (run.aiSkill || 'pro') === (previous.aiSkill || 'pro') &&
          (run.aiRacecraft || 'clean') === (previous.aiRacecraft || 'clean') &&
          !!run.aiFieldSignature && run.aiFieldSignature === previous.aiFieldSignature &&
          Number(run.gridSlot) === Number(previous.gridSlot) &&
          Number(run.gridSize) === Number(previous.gridSize);
      }
      scope.runView = null;
      function refreshRunView() {
        var run = scope.session && scope.session.lastRun;
        if (!run) { scope.runView = null; return; }
        var previous = ((scope.session && scope.session.history) || [])[0] || null;
        // A lap on another compound is a different car. Comparing it would
        // credit a super-soft lap to a hard-tyre setup, or the reverse, and the
        // PB filter in Lua already refuses to cross compounds.
        var comparable = sameBenchmarkConditions(run, previous);
        var lapDelta = comparable && isNum(run.bestLap) && isNum(previous.bestLap)
          ? run.bestLap - previous.bestLap : null;
        var fuelDelta = comparable && isNum(run.fuelUsed) && isNum(previous.fuelUsed)
          ? run.fuelUsed - previous.fuelUsed : null;
        scope.runView = {
          driver: run.driver === 'ai' ? 'AI' : 'You',
          pbText: run.isPersonalBest ? 'Personal best'
            : (isNum(run.personalBest) ? 'PB ' + fmtLap(run.personalBest) : ''),
          lapDeltaText: lapDelta == null ? ''
            : (lapDelta <= 0 ? '\u2212' : '+') + Math.abs(lapDelta).toFixed(3) + ' s vs previous',
          fuelDeltaText: fuelDelta == null ? ''
            : (fuelDelta <= 0 ? '\u2212' : '+') + Math.abs(fuelDelta).toFixed(1) + ' L vs previous',
          comparisonText: previous && !comparable
            ? 'No direct comparison: the previous run used different or incomplete event, opponent field, or setup conditions.' : '',
          compoundText: run.compound && run.compound !== scope.tyres.compound
            ? 'Current Garage setup uses ' + (scope.compoundLabel(scope.tyres.compound) || scope.tyres.compound) +
              '; last run used ' + (scope.compoundLabel(run.compound) || run.compound) : '',
          changedText: setupChanges(run.setup, scope.garage.setup)
        };
      }
      scope.setupMatchesRun = function () {
        var run = scope.session && scope.session.lastRun;
        if (!run || !run.setup || !scope.garage.setup) return true;
        for (var key in run.setup) {
          if (!Object.prototype.hasOwnProperty.call(run.setup, key)) continue;
          if (run.setup[key] != null && scope.garage.setup[key] !== run.setup[key]) return false;
        }
        return true;
      };
      scope.runNote = '';
      scope.loadRunSetup = function () {
        var run = scope.session && scope.session.lastRun;
        if (!run || !run.setup || !scope.garage.setup || (scope.session && scope.session.waiting)) return;
        var changed = 0;
        scope.setupFields.forEach(function (field) {
          var value = run.setup[field.key];
          if (value == null || scope.garage.setup[field.key] === value) return;
          if (setGarageValue(field.key, value, false)) changed++;
        });
        scope.runNote = changed
          ? changed + ' value' + (changed === 1 ? '' : 's') + ' loaded from that run'
          : 'Setup already matches that run';
        scheduleUi(function () { scope.runNote = ''; }, 3000);
      };
      function resultsDialog() {
        return element[0].querySelector('.gt3-results');
      }
      scope.openResults = function () {
        var dialog = resultsDialog();
        if (!dialog || !scope.session || !scope.session.lastRun) return;
        refreshClassification();
        if (!dialog.open) dialog.showModal();
        buildSectorMap(0);
      };
      scope.closeResults = function () {
        var dialog = resultsDialog();
        if (dialog && dialog.open) dialog.close();
      };
      scope.fuelRequired = function () {
        var s=scope.session || {}, laps=hud.laps || 0;
        return s.fuelRate > 0 && laps > 0 ? Math.ceil(s.fuelRate * laps) : null;
      };
      scope.retryGarage = function () {
        scope.sessionError = '';
        clearSessionOverlays();
        sendSession('retry', []);
      };
      scope.$on('GT3SessionFlow', function (_, payload) {
        scope.$evalAsync(function () {
          if (!payload || typeof payload !== 'object') return;
          scope.raceDiagnostics = payload.raceDiagnostics === true;
          lastLinkAt = Date.now();
          diag.lastSession = payload;
          var fresh = !scope.session || (payload.token != null && payload.token !== scope.session.token);
          if (fresh || payload.phase !== 'GARAGE_WARMUP' || !payload.lastRun) scope.closeResults();
          if (fresh) {
            clearEventApplyPending();
            scope.eventFormDirty = false;
            scope.garage.setup = null;
            scope.garage.slot = null;
            scope.garage.slots.length = 0;
            scope.garage.gridSize = 0;
            pendingSetup = {};
            touchedAt = {};
            heldKey = null;
            if (flushTimer) { cancelUiTimeout(flushTimer); flushTimer = null; }
            warmupSig = '';
            localSlot = null;
            scope.garageDriver = 'human';
            baseline = null;
            loadedPreset = null;
            scope.previewOnly = false;
            scope.garageCardOpen = false;
            scope.garageCardFocus = 'setup';
            committed = {};
            lastEdit = null;
            scope.lastEdit = null;
            refreshPresetList();
            // A restart must not keep the previous attempt's finish card,
            // intro banner or queued wipes over the garage.
            clearSessionOverlays();
          }
          scope.session = payload;
          if(fresh || payload.phase!=='GARAGE_WARMUP'){wk.close();wk.current=null;wk.entry=null;wk.frames=[];wk.request=null;}
          if(payload.weekend){
            wk.data=payload.weekend;
            if(wk.saved && wk.data.message){wk.form=angular.copy(wk.data.options);wk.saved=false;}
          }
          if (fresh || payload.phase !== 'RACING') scope.pitState=null;
          if (fresh || (payload.phase!=='GARAGE_WARMUP' && payload.phase!=='RACING')) scope.pitOpen=false;
          if (payload.eventError && !payload.waiting) clearEventApplyPending();
          scope.garageCamera = payload.camera || (payload.trackside ? 'trackside' : 'pit');
          if (payload.cameraAngle != null) scope.garageAngle = Number(payload.cameraAngle) || 1;
          if (payload.tyres) applyTyres(payload.tyres);
          if (payload.driverChoice === 'ai' || payload.driverChoice === 'human') {
            scope.garageDriver = payload.driverChoice;
          }
          if (payload.intent && (payload.intent.aiRacecraft === 'patient' ||
              payload.intent.aiRacecraft === 'clean' || payload.intent.aiRacecraft === 'assertive')) {
            scope.garageRacecraft = payload.intent.aiRacecraft;
          }
          if (payload.intent && !scope.eventFormDirty) {
            scope.eventForm.eventFormat = payload.intent.eventFormat === 'qualifying' ? 'qualifying' : 'race';
            if (scope.eventForm.eventFormat === 'qualifying') {
              scope.eventForm.raceLaps = 1;
              scope.eventForm.raceLapsBeforeQualifying = [1, 2, 3, 5].indexOf(Number(payload.intent.raceLapsBeforeQualifying)) !== -1
                ? Number(payload.intent.raceLapsBeforeQualifying) : 5;
            } else if ([1, 2, 3, 5].indexOf(Number(payload.intent.raceLaps)) !== -1) {
              scope.eventForm.raceLaps = Number(payload.intent.raceLaps);
              scope.eventForm.raceLapsBeforeQualifying = scope.eventForm.raceLaps;
            }
            if ([1, 3, 6, 9, 12].indexOf(Number(payload.intent.opponentCount)) !== -1) scope.eventForm.opponentCount = Number(payload.intent.opponentCount);
            if (['club', 'sport', 'pro'].indexOf(payload.intent.aiSkill) !== -1) scope.eventForm.aiSkill = payload.intent.aiSkill;
          }
          updateReadyChecks();
          var phase = payload.phase;
          var garage = phase === 'GARAGE_WARMUP';
          var staging = phase === 'STAGING_ROLLING';
          // The launch is the cockpit shot, but the broadcast apps still carry
          // the grid: keep the empty race instruments off, and let the tower,
          // leaderboard and ticker show the parked field.
          setHudStage(garage, staging || phase === 'ROLLING_COUNTDOWN' || phase === 'LAUNCH');
          scope.sessionError = String(payload.error || '').replace(/^.*?:\d+:\s*/, '');
          scope.garageStatus = payload.error ? 'Setup interrupted' :
            payload.retrying ? 'Restarting session' : payload.returning ? 'Returning to Garage' :
            payload.rebuildingEvent ? 'Rebuilding race field' : payload.waiting ? 'Applying setup' : payload.ready ? ((payload.field || []).some(function (car) { return !car.player && car.speed > 8; }) ? 'AI warm-up live' : 'Waiting for cars to roll') : 'Preparing garage';
          var rollout = payload.staging || {};
          var geared = Number(rollout.geared) || 0;
          var gridSize = Number(rollout.total) || 0;
          var speedText = rollout.minKmh != null && rollout.maxKmh != null
            ? 'Settling ' + Math.round(rollout.minKmh) + '\u2013' + Math.round(rollout.maxKmh) + ' km/h' : null;
          scope.gantrySeconds = payload.countdown != null ? Math.ceil(payload.countdown) : null;
          scope.gantryProgress = payload.countdown != null && payload.countdownDuration > 0
            ? Math.max(0, Math.min(100, 100 * payload.countdown / payload.countdownDuration)) : 0;
          scope.gantryStatus = payload.green ? 'Track clear' :
            (payload.blockers && payload.blockers.length) ? 'Rollout stopped' :
            payload.error ? 'Start interrupted' :
            rollout.halted ? 'Rollout stopped' :
            !rollout.prepared ? 'Placing rolling formation' :
            staging ? (geared + ' of ' + gridSize + ' in gear') :
            payload.formationLost ? 'Reforming rolling formation' :
            scope.gantrySeconds != null ? 'Hold pace' : speedText || 'Hold formation';
          scope.gantryDetail = !payload.green && rollout.prepared && staging && geared < gridSize
            ? 'Waiting on ' + (gridSize - geared) + (gridSize - geared === 1 ? ' car' : ' cars') : '';
          // The car's own baseline, not this card's first payload: Undo,
          // Revert and every changed marker compare against it.
          if (payload.baseSetup) baseline = angular.copy(payload.baseSetup);
          applyGarageSetup(payload.setup);
          refreshClassification();
          refreshRunView();
          if (payload.gridSlot != null &&
              (localSlot == null || payload.gridSlot === localSlot || Date.now() - localSlotAt > 600)) {
            scope.garage.slot = payload.gridSlot;
            localSlot = null;
          }
          var size = Number(payload.gridSize) || 0;
          if (size !== scope.garage.gridSize) {
            scope.garage.gridSize = size;
            scope.garage.opponentCount = Math.max(0, size - 1);
            scope.garage.slots.length = 0;
            for (var position = 1; position <= size; position++) scope.garage.slots.push(position);
          }
          var cars = [];
          var field = Array.isArray(payload.field) ? payload.field : [];
          for (var index = 0; index < field.length; index++) {
            var car = field[index];
            if (car && !car.player) cars.push(car);
          }
          scope.warmupMoving = cars.filter(function (car) { return car.state === 'moving'; }).length;
          if (garage && payload.ready && !payload.waiting && !payload.error) scope.garageStatus =
            payload.warmupTotal ? (payload.warmupSeated || 0)+' / '+payload.warmupTotal+' opponents in boxes' : 'Ready to start';
          var sig = '';
          for (var c = 0; c < cars.length; c++) sig += cars[c].id + '|' + cars[c].number + '|' + cars[c].name + '|' + cars[c].style + '|' + cars[c].box + '|' + cars[c].parked + '|' + cars[c].speed + ',';
          if (sig !== warmupSig) { warmupSig = sig; scope.warmupCars = cars; }
        });
      });

      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          lastLinkAt = Date.now();
          diag.lastRace = data;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
            var field = normField(data.standings);
            field.forEach(function (c) { c.isMe = (c.isPlayer === true) || (playerId != null && c.id === playerId); });
            field.forEach(function (c, i) { c.index = i; });
            hud.total = field.length;
            var live = applySession(data, field);
            detectPosition(field, live);
            applyFastestLap(data, field, live);
            prev.hadFeed = true;
          } catch (e) {
            // never let a malformed payload kill the overlay
            recordError('payload: ' + errorText(e));
            if (window.console) console.warn('[GT3RaceEvents] payload error', e);
          }
        });
      });

      /* feed watchdog + lifecycle */
      var lastMessage = 0;
      var frameTicks = 0;
      var timer = $interval(function () {
        refreshLink();
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.live = false;
          prev.hadFeed = false; prev.pos = null; prev.order = null; prev.lap = null; prev.flag = null; prev.state = null;
        }
        // The GE publisher owns feed cadence; this timer only watches link health.
        // Resize drives frame measurement, with a slow fallback for missed events.
        if (++frameTicks >= 4) { frameTicks = 0; updateFrame(); }
      }, 1000);
      var onResize = function () { scope.$evalAsync(updateFrame); };
      window.addEventListener('resize', onResize);
      scheduleUi(updateFrame, 0);

      /* -------- garage keyboard navigation --------
         Arrow keys walk the card in DOM order. Sliders keep their native
         left/right value change and their up/down still moves the focus ring;
         a select keeps its native up/down while left/right moves on. Tab is
         never trapped and Escape just drops focus. */
      function garageFocusables() {
        if (!scope.garageCardOpen) return [];
        var card = element[0] && element[0].querySelector ? element[0].querySelector('.garage-card') : null;
        if (!card) return [];
        var nodes = card.querySelectorAll('button, input[type=range], select');
        var out = [];
        for (var i = 0; i < nodes.length; i++) {
          var node = nodes[i];
          if (node.disabled) continue;
          if (node.offsetParent === null) continue;
          out.push(node);
        }
        return out;
      }
      var onGarageKey = function (event) {
        if(scope.pitOpen){
          if(event.key==='Escape'){event.preventDefault();event.stopPropagation();scope.$evalAsync(scope.closePitPlan);}
          return;
        }
        if(wk.open){
          if(event.key==='Escape'){event.preventDefault();scope.$evalAsync(wk.close);}
          return;
        }
        if (!scope.session || scope.session.phase !== 'GARAGE_WARMUP') return;
        var dialog = resultsDialog();
        if (dialog && dialog.open) return;
        var key = event && event.key;
        if (key !== 'ArrowLeft' && key !== 'ArrowRight' && key !== 'ArrowUp' && key !== 'ArrowDown' && key !== 'Escape') return;
        var target = event.target;
        if (target && target.tagName === 'INPUT' && target.type !== 'range') return;
        var controls = garageFocusables();
        if (!controls.length) return;
        if (key === 'Escape') {
          if (scope.garageCardOpen) {
            scope.$evalAsync(function () { scope.closeGarageCard(); });
            event.preventDefault();
          } else if (target && target.blur && target.tagName !== 'BODY') {
            target.blur(); event.preventDefault();
          }
          return;
        }
        var vertical = key === 'ArrowUp' || key === 'ArrowDown';
        if (target && target.tagName === 'INPUT' && target.type === 'range' && !vertical) return;
        if (target && target.tagName === 'SELECT' && vertical) return;
        event.preventDefault();
        var index = -1;
        for (var i = 0; i < controls.length; i++) if (controls[i] === target) index = i;
        var step = (key === 'ArrowRight' || key === 'ArrowDown') ? 1 : -1;
        var next = index < 0 ? 0 : (index + step + controls.length) % controls.length;
        try { controls[next].focus(); } catch (e) { /* focus can be refused */ }
      };
      var onVisibility = function () {
        var hidden = !!(window.document && window.document.hidden);
        emit("if extensions.gt3RaceControl and extensions.gt3RaceControl.setFeedPaused then extensions.gt3RaceControl.setFeedPaused(" +
          (hidden ? 'true' : 'false') + ") end");
      };
      if (window.document && window.document.addEventListener) {
        window.document.addEventListener('keydown', onGarageKey, true);
        window.document.addEventListener('visibilitychange', onVisibility);
      }

      scope.$on('$destroy', function () {
        destroyed = true;
        setHudStage(false, false);
        scope.stepRelease();
        for (var timeoutIndex = pendingUiTimeouts.length - 1; timeoutIndex >= 0; timeoutIndex--) {
          $timeout.cancel(pendingUiTimeouts[timeoutIndex]);
        }
        pendingUiTimeouts = [];
        flushTimer = finishTimer = introTimer = railTimer = eventApplyTimer = null;
        $interval.cancel(timer);
        window.removeEventListener('resize', onResize);
        if (window.removeEventListener) {
          window.removeEventListener('error', onWindowError);
          window.removeEventListener('keydown', onKey);
        }
        if (window.document && window.document.removeEventListener) {
          window.document.removeEventListener('keydown', onGarageKey, true);
          window.document.removeEventListener('visibilitychange', onVisibility);
        }
      });
    }
  };
}]);
