# MongoDB Sharding Setup

## Архитектура

- **Config Server** (configsvr1) - хранит метаданные о шардировании
- **Mongos Router** (mongos1) - роутер запросов, распределяет запросы между шардами
- **Shard 1** (shard1) - первый шард для хранения данных
- **Shard 2** (shard2) - второй шард для хранения данных
- **pymongo-api** - приложение, подключающееся к Mongos

## Запуск проекта

```shell
docker-compose up -d
```

## Инициализация шардирования

После запуска контейнеров необходимо выполнить следующие шаги для инициализации шардирования:

### Шаг 1: Инициализация Config Server

Инициализируем replica set для Config Server:

```shell
docker-compose exec -T configsvr1 mongosh --port 27019 --quiet <<EOF
rs.initiate({
  _id: "configReplSet",
  configsvr: true,
  members: [
    { _id: 0, host: "configsvr1:27019" }
  ]
})
EOF
```
### Шаг 2: Инициализация Shard 1

Инициализируем replica set для первого шарда:

```shell
docker-compose exec -T shard1 mongosh --port 27018 --quiet <<EOF
rs.initiate({
  _id: "shard1ReplSet",
  members: [
    { _id: 0, host: "shard1:27018" }
  ]
})
EOF
```

### Шаг 3: Инициализация Shard 2

Инициализируем replica set для второго шарда:

```shell
docker-compose exec -T shard2 mongosh --port 27020 --quiet <<EOF
rs.initiate({
  _id: "shard2ReplSet",
  members: [
    { _id: 0, host: "shard2:27020" }
  ]
})
EOF
```

### Шаг 4: Добавление шардов в кластер

Подключаемся к Mongos и добавляем шарды в кластер:

```shell
docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
sh.addShard("shard1ReplSet/shard1:27018")
sh.addShard("shard2ReplSet/shard2:27020")
EOF
```

### Шаг 5: Включение шардирования для базы данных

Включаем шардирование для базы данных `somedb`:

```shell
docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
sh.enableSharding("somedb")
EOF
```

### Шаг 6: Создание шард-ключа для коллекции

Создаем индекс и включаем шардирование для коллекции `helloDoc` с использованием поля `age` как шард-ключа:

```shell
docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
use somedb
db.helloDoc.createIndex({ age: 1 })
sh.shardCollection("somedb.helloDoc", { age: 1 })
EOF
```
