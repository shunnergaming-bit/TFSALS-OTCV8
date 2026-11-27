FROM alpine:3.22 AS build
RUN apk add --no-cache \
  build-base \
  boost-dev \
  cmake \
  fmt-dev \
  luajit-dev \
  mariadb-connector-c-dev \
  openssl-dev \
  pugixml-dev \
  samurai

COPY cmake /usr/src/forgottenserver/cmake/
COPY src /usr/src/forgottenserver/src/
COPY CMakeLists.txt CMakePresets.json /usr/src/forgottenserver/
WORKDIR /usr/src/forgottenserver
# Liczba rownoleglych jobow kompilacji. game.cpp i luascript.cpp potrafia zjesc po ~2 GB kazdy -
# przy nproc maszyna szla w OOM i przestawala odpowiadac. Domyslna wartosc jest ostrozna (2);
# docker-compose.yml podaje 4, bo VPS ma 6 rdzeni i 4 GB swapu. Podnosic tylko razem ze swapem.
ARG BUILD_JOBS=2
RUN cmake --preset default -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DUSE_LUAJIT=ON  && cmake --build build --parallel "${BUILD_JOBS}"  && install -m755 "$(find build -type f -name tfs -perm -u+x | head -n1)" /usr/local/bin/tfs

FROM alpine:3.22
RUN apk add --no-cache \
  boost-iostreams \
  boost-locale \
  boost-system \
  boost-json \
  fmt \
  luajit \
  mariadb-connector-c \
  openssl \
  pugixml

COPY --from=build /usr/local/bin/tfs /bin/tfs
COPY data /srv/data/
# Bez key.pem: klucz prywatny protokolu nie trafia do warstwy obrazu (audyt 26.11.2026, 15-05).
# Dzialajacy kontener i tak czyta go z wolumenu ./server:/srv (docker-compose.yml).
COPY LICENSE README.md *.dist *.sql /srv/

EXPOSE 7171 7172
WORKDIR /srv
VOLUME /srv
ENTRYPOINT ["/bin/tfs"]
