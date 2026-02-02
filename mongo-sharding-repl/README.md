# MongoDB Sharding + Replication Setup

## Архитектура

- **Config Server** (configsvr1) - хранит метаданные о шардировании
- **Mongos Router** (mongos1) - роутер запросов, распределяет запросы между шардами
- **Shard 1 Replica Set** - первый шард с репликацией (primary + 2 secondary)
- **Shard 2 Replica Set** - второй шард с репликацией (primary + 2 secondary)
- **pymongo-api** - приложение, подключающееся к Mongos

## Запуск проекта

```shell
docker-compose up -d
```

## Инициализация шардирования и репликации

После запуска контейнеров необходимо выполнить следующие шаги:

### Шаг 1: Инициализация Config Server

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

### Шаг 2: Инициализация Shard 1 Replica Set

Инициализируем replica set для первого шарда с тремя репликами:

```shell
docker-compose exec -T shard1 mongosh --port 27018 --quiet <<EOF
rs.initiate({
  _id: "shard1ReplSet",
  members: [
    { _id: 0, host: "shard1:27018" },
    { _id: 1, host: "shard1-secondary1:27018" },
    { _id: 2, host: "shard1-secondary2:27018" }
  ]
})
EOF
```

### Шаг 3: Инициализация Shard 2 Replica Set

Инициализируем replica set для второго шарда с тремя репликами:

```shell
docker-compose exec -T shard2 mongosh --port 27020 --quiet <<EOF
rs.initiate({
  _id: "shard2ReplSet",
  members: [
    { _id: 0, host: "shard2:27020" },
    { _id: 1, host: "shard2-secondary1:27020" },
    { _id: 2, host: "shard2-secondary2:27020" }
  ]
})
EOF
```

### Шаг 4: Добавление шардов в кластер

```shell
docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
sh.addShard("shard1ReplSet/shard1:27018")
sh.addShard("shard2ReplSet/shard2:27020")
EOF
```

### Шаг 5: Включение шардирования для базы данных

```shell
docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
sh.enableSharding("somedb")
EOF
```

### Шаг 6: Создание шард-ключа для коллекции

```shell
docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
use somedb
db.helloDoc.createIndex({ age: 1 })
sh.shardCollection("somedb.helloDoc", { age: 1 })
EOF
```

## Проверка репликации

### Проверка статуса Shard 1 Replica Set

```shell
docker-compose exec -T shard1 mongosh --port 27018 --quiet <<EOF
rs.status()
EOF
```

### Проверка статуса Shard 2 Replica Set

```shell
docker-compose exec -T shard2 mongosh --port 27020 --quiet <<EOF
rs.status()
EOF
```
