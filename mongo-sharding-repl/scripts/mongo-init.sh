#!/bin/bash

###
# Скрипт для автоматической инициализации шардирования и репликации MongoDB
###

set -e

docker-compose exec -T configsvr1 mongosh --port 27019 --quiet <<EOF
rs.initiate({
  _id: "configReplSet",
  configsvr: true,
  members: [
    { _id: 0, host: "configsvr1:27019" }
  ]
})
EOF

sleep 5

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

sleep 5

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

sleep 5

docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
sh.addShard("shard1ReplSet/shard1:27018")
sh.addShard("shard2ReplSet/shard2:27020")
EOF

docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
sh.enableSharding("somedb")
EOF

docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
use somedb
db.helloDoc.createIndex({ age: 1 })
sh.shardCollection("somedb.helloDoc", { age: 1 })
EOF

docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
use somedb
for(var i = 0; i < 1000; i++) db.helloDoc.insertOne({age:i, name:"ly"+i})
EOF

docker-compose exec -T mongos1 mongosh --port 27017 --quiet <<EOF
sh.status()
EOF
