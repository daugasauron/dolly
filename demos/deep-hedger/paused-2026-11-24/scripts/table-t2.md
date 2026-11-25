<!-- SPY b: FileNotFoundError(2, 'No such file or directory') -->
| | GOOG | BAC | F | AAPL-0612 | SPY |
|---|---|---|---|---|---|
| contracts, expiries (days) | 181, 7 (3 to 49) | 100, 4 (3 to 19) | 63, 4 (3 to 19) | 195, 8 (2 to 49) | 208, 8 (2 to 55) |
| stock cost, bp | 0.14 | 0.89 | 3.37 | 0.17 | 0.07 |
| history: keep, swing, lean, a usual day % (degrees of freedom) | 0.977, 0.070, -0.036, 2.09 (4.1) | 0.976, 0.079, -0.048, 2.09 (5.5) | 0.993, 0.051, -0.013, 3.11 (4.4) | 0.960, 0.086, -0.048, 1.90 (4.8) | 0.965, 0.091, -0.098, 0.91 |
| the stock's own days calmed by the state: skewness, excess kurtosis (the days as they were) | +0.40, 11.5 (+0.21, 6.9) | -0.04, 2.7 (-0.33, 11.1) | -0.70, 8.5 (-0.12, 8.5) | -0.08, 3.3 (-0.16, 6.3) | -0.85, 3.7 (-0.58, 13.2) |
| iterations | 1120 / 1140 | 2740 / 3020 | 3560 / 3960 | 1260 / 1260 | 1020 / - |
| loss a contract, all | 0.339 / 0.317 | 0.192 / 0.194 | 0.167 / 0.160 | 0.510 / 0.477 | 8.381 / - |
| loss, out of the money | 0.528 / 0.498 | 0.330 / 0.333 | 0.274 / 0.265 | 0.780 / 0.724 | 13.042 / - |
| bids and asks inside the market's | 63% / 64% | 54% / 54% | 47% / 47% | 58% / 59% | 28% / - |
| a shock's law by period, the state apart: skewness (against the calmed days') | -0.1 to +1.0 / -0.2 to +1.1 | -1.0 to +0.4 / -1.0 to +0.3 | -0.5 to +1.0 / -0.5 to +0.9 | -1.9 to +2.5 / -1.7 to +1.5 | -2.8 to +0.5 / - |
| the same: excess kurtosis | +0.5 to +4.8 / +3.3 to +6.2 | +1.4 to +7.0 / +5.2 to +7.0 | +0.5 to +3.8 / +3.8 to +5.8 | +0.8 to +22.6 / +2.9 to +15.1 | +0.1 to +7.9 / - |
| the paths' days by period, the state in: skewness (against the days as they were) | -0.1 to +1.1 / -0.2 to +1.2 | -1.1 to +0.4 / -1.0 to +0.3 | -0.5 to +1.0 / -0.5 to +0.9 | -2.2 to +2.5 / -2.1 to +1.4 | -3.2 to +0.8 / - |
| the same: excess kurtosis | +1.3 to +5.6 / +3.4 to +7.3 | +2.8 to +11.1 / +6.0 to +11.8 | +0.9 to +4.1 / +3.8 to +5.9 | +2.5 to +24.0 / +4.8 to +20.0 | +1.4 to +15.3 / - |
| at the money, model less market, vol points: mean over expiries | +0.3 / +0.2 | +0.0 / +0.0 | +0.8 / +0.8 | +0.1 / +0.1 | +0.1 / - |
| 25-delta risk reversal, model less market: shortest expiry, mean of the rest | -0.4, +0.6 / +0.0, +0.7 | -0.1, +0.0 / +0.2, +0.1 | -0.3, +0.5 / -0.1, +0.6 | +0.5, +0.1 / +0.6, +0.1 | +1.3, +0.0 / - |
| 25-delta butterfly, model less market: shortest expiry, mean of the rest | +0.2, +0.1 / +0.0, +0.1 | +0.2, +0.3 / +0.3, +0.3 | -0.6, -0.8 / -1.1, -0.7 | +0.2, +0.1 / +0.3, +0.0 | -0.1, +0.0 / - |
| market's 25-delta risk reversal and butterfly, shortest and longest expiry | 0.3, 1.0; 1.2, 0.4 | 2.4, 0.5; 3.2, 0.2 | -1.1, 2.5; -0.0, 0.8 | 2.6, 0.9; 3.1, 0.6 | 3.8, 0.3; 5.0, 0.5 |
| far calls / far puts: model's middle in the market's band (0 bid, 1 ask) | -0.06/-0.44 / +0.05/-0.29 | -0.55/-0.15 / -0.62/-0.25 | +nan/-0.05 / +nan/-0.05 | +0.04/-0.14 / -0.02/-0.12 | -2.97/-5.82 / - |
| model's spread over the market's, out of the money: median (quartiles); in the money: median | 1.00 (0.79 to 1.38); 0.24 / 1.00 (0.80 to 1.40); 0.24 | 2.76 (1.09 to 3.32); 0.18 / 2.75 (1.09 to 3.32); 0.18 | 2.32 (1.46 to 3.01); 0.33 / 2.36 (1.45 to 3.06); 0.33 | 1.01 (0.78 to 1.33); 0.13 / 1.01 (0.78 to 1.34); 0.13 | 1.25 (1.03 to 1.81); 0.03 / - |
| the nearest closure; its miss (log half-spreads: quartile range and median's size); an expiry's number, least to most | 2; 0.56; 0.015 to 0.263 / 2; 0.56; 0.0146 to 0.226 | 2; 0.31; 0.0104 to 0.0177 / 2; 0.29; 0.0102 to 0.0165 | 1; 0.35; 0.00432 to 0.0193 / 2; 0.37; 0.0163 to 0.0335 | 2; 0.50; 0.00589 to 0.0817 / 2; 0.50; 0.00615 to 0.0767 | 2; 0.30; 0.000571 to 0.00358 / - |
