# Задание 8. Выявление и устранение «горячих» шардов

## Проблема

Из-за категории «Электроника» произошла перегрузка одного из шардов MongoDB, так как 70% запросов приходилось именно на эти товары. Товары из популярных категорий могут создавать непропорциональную нагрузку на отдельные узлы.

## Метрики для отслеживания состояния шардов

### 1. Метрики распределения данных

#### Распределение документов по шардам
```javascript
// Проверка распределения документов в коллекции products
db.products.getShardDistribution()

// Проверка распределения по конкретному шарду
sh.status()
```

#### Распределение по категориям
```javascript
// Подсчет документов по категориям на каждом шарде
sh.forEachShard(function(shard) {
    print("Shard: " + shard._id);
    sh.getDB("somedb").products.aggregate([
        { $group: { _id: "$category", count: { $sum: 1 } } },
        { $sort: { count: -1 } }
    ]).forEach(printjson);
});
```

### 2. Метрики нагрузки на шарды

#### Количество операций чтения/записи
```javascript
// Статистика операций по шардам
db.serverStatus().shardingStatistics

// Детальная статистика по каждому шарду
sh.forEachShard(function(shard) {
    print("Shard: " + shard._id);
    printjson(sh.getDB("admin").serverStatus().opcounters);
});
```

#### Время выполнения запросов
```javascript
// Включение профилирования для медленных запросов
db.setProfilingLevel(1, { slowms: 100 })

// Анализ медленных запросов по шардам
db.system.profile.find({ millis: { $gt: 100 } }).sort({ ts: -1 })
```

### 3. Метрики использования ресурсов

#### Использование дискового пространства
```javascript
// Размер данных на каждом шарде
sh.forEachShard(function(shard) {
    print("Shard: " + shard._id);
    var stats = sh.getDB("somedb").stats();
    print("Data size: " + stats.dataSize);
    print("Storage size: " + stats.storageSize);
});
```

#### Использование памяти и CPU
```javascript
// Статистика ресурсов через serverStatus
db.serverStatus().mem
db.serverStatus().metrics.cpu
```

### 4. Метрики балансировки

#### Статус балансировщика
```javascript
// Проверка статуса балансировщика
sh.getBalancerState()

// Статистика миграций
sh.status().balancer
```

#### Количество чанков на каждом шарде
```javascript
// Распределение чанков по шардам
sh.status().shards.forEach(function(shard) {
    print("Shard: " + shard._id);
    print("Chunks: " + shard.chunks);
});
```

## Механизмы автоматического перераспределения данных

### 1. Настройка автоматической балансировки

#### Включение балансировщика
```javascript
// Включение балансировщика (включен по умолчанию)
sh.startBalancer()

// Настройка окна балансировки (для снижения нагрузки в пиковые часы)
sh.setBalancerWindow({
    start: "02:00",
    stop: "06:00"
})
```

#### Настройка пороговых значений для балансировки
```javascript
// Установка порога разницы в размере чанков (по умолчанию 2)
sh.setBalancerThreshold(2)

// Проверка текущего порога
sh.getBalancerThreshold()
```

### 2. Ручное перераспределение чанков

#### Перемещение чанков с перегруженного шарда
```javascript
// Получение информации о чанках категории "Электроника"
use config
db.chunks.find({ 
    ns: "somedb.products",
    shard: "shard1"  // перегруженный шард
}).forEach(function(chunk) {
    // Проверка диапазона чанка
    print("Chunk: " + chunk._id);
    print("Min: " + chunk.min);
    print("Max: " + chunk.max);
    
    // Перемещение чанка на другой шард
    sh.moveChunk("somedb.products", chunk.min, "shard2");
});
```

#### Разделение больших чанков
```javascript
// Разделение чанка категории "Электроника" на более мелкие
sh.splitFind("somedb.products", { category: "Электроника" })

// Разделение по конкретному значению
sh.splitAt("somedb.products", { category: "Электроника", _id: ObjectId("...") })
```

### 3. Изменение стратегии шардирования для проблемной категории

#### Создание отдельной коллекции для популярной категории
```javascript
// Создание отдельной коллекции products_electronics
db.products_electronics.createIndex({ _id: 1 })
sh.shardCollection("somedb.products_electronics", { _id: "hashed" })

// Миграция данных категории "Электроника"
db.products.find({ category: "Электроника" }).forEach(function(doc) {
    db.products_electronics.insert(doc);
});
```

#### Использование составного шард-ключа для равномерного распределения
```javascript
// Изменение шард-ключа на составной {category: 1, _id: 1}
// Требует пересоздания коллекции и миграции данных
sh.shardCollection("somedb.products", { category: 1, _id: 1 })
```

### 4. Настройка мониторинга и алертов

#### Скрипт для мониторинга дисбаланса
```javascript
// Скрипт для проверки дисбаланса нагрузки
function checkShardBalance() {
    var shards = sh.status().shards;
    var maxOps = 0;
    var minOps = Infinity;
    var shardStats = {};
    
    shards.forEach(function(shard) {
        var stats = sh.getDB("admin").serverStatus().opcounters;
        var totalOps = stats.insert + stats.query + stats.update + stats.delete;
        shardStats[shard._id] = totalOps;
        if (totalOps > maxOps) maxOps = totalOps;
        if (totalOps < minOps) minOps = totalOps;
    });
    
    var imbalance = (maxOps - minOps) / maxOps * 100;
    
    if (imbalance > 30) {  // Порог дисбаланса 30%
        print("WARNING: Shard imbalance detected!");
        print("Max operations: " + maxOps);
        print("Min operations: " + minOps);
        print("Imbalance: " + imbalance + "%");
        
        // Автоматический запуск балансировки
        if (!sh.getBalancerState()) {
            sh.startBalancer();
        }
    }
    
    return shardStats;
}

// Запуск проверки каждые 5 минут
setInterval(checkShardBalance, 5 * 60 * 1000);
```

## Примеры команд и настроек MongoDB

### Проверка текущего распределения данных
```javascript
// Общая статистика по коллекции products
db.products.getShardDistribution()

// Детальная статистика по каждому шарду
sh.forEachShard(function(shard) {
    print("\n=== Shard: " + shard._id + " ===");
    var count = sh.getDB("somedb").products.countDocuments();
    print("Total documents: " + count);
    
    // Распределение по категориям
    sh.getDB("somedb").products.aggregate([
        { $group: { _id: "$category", count: { $sum: 1 } } },
        { $sort: { count: -1 } }
    ]).forEach(function(cat) {
        print(cat._id + ": " + cat.count);
    });
});
```

### Выявление "горячего" шарда
```javascript
// Проверка нагрузки на шарды
sh.forEachShard(function(shard) {
    print("\n=== Shard: " + shard._id + " ===");
    var status = sh.getDB("admin").serverStatus();
    
    // Операции чтения/записи
    print("Queries: " + status.opcounters.query);
    print("Inserts: " + status.opcounters.insert);
    print("Updates: " + status.opcounters.update);
    
    // Использование памяти
    print("Memory resident: " + status.mem.resident + " MB");
    
    // Время работы
    print("Uptime: " + status.uptime + " seconds");
});
```

### Автоматическое перераспределение при обнаружении дисбаланса
```javascript
// Настройка автоматической балансировки с порогом
sh.setBalancerThreshold(1)  // Более агрессивная балансировка

// Принудительный запуск балансировки
sh.startBalancer()

// Проверка статуса балансировки
sh.isBalancerRunning()
```
