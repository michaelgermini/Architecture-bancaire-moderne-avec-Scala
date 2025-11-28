# 7.2. Ledger append-only et stratégies de snapshot

## La chaîne des vérités : quand chaque écriture devient immuable

Imaginez un instant un livre de comptes ancestral où chaque transaction est inscrite à l'encre indélébile, page après page, formant une chaîne ininterrompue de vérités financières. Chaque nouvelle écriture s'ajoute aux précédentes, créant un historique immuable qui résiste à toute falsification. Dans les systèmes financiers modernes, le ledger append-only incarne cette sagesse ancestrale, garantissant l'intégrité des transactions par la seule possibilité d'ajout.

Cette approche transforme les bases de données traditionnelles en registres immuables, où la vérité historique devient la seule source d'information fiable, ouvrant la voie à l'auditabilité parfaite et à la résilience sans égale.

### Principes du ledger append-only

#### Immuabilité et append-only semantics

```scala
// Principes fondamentaux du ledger append-only
object AppendOnlyLedgerPrinciples {

  // Interface du ledger append-only
  trait AppendOnlyLedger[F[_]] {
    def append(entry: LedgerEntry): F[AppendResult]
    def read(from: Offset, limit: Int): F[List[LedgerEntry]]
    def readRange(from: Offset, to: Offset): F[List[LedgerEntry]]
    def getLatestOffset: F[Offset]
    def verifyIntegrity(): F[IntegrityStatus]
  }

  // Entrée de ledger immuable
  sealed trait LedgerEntry {
    def id: EntryId
    def sequenceNumber: Long  // Numéro séquentiel unique
    def timestamp: Instant
    def payload: Array[Byte]  // Données sérialisées
    def hash: String          // Hash de l'entrée
    def previousHash: String  // Hash de l'entrée précédente
  }

  // Résultat d'ajout
  case class AppendResult(
    entryId: EntryId,
    offset: Offset,
    hash: String,
    timestamp: Instant
  )

  // Status d'intégrité
  sealed trait IntegrityStatus
  case object IntegrityValid extends IntegrityStatus
  case class IntegrityCompromised(brokenAt: Offset, reason: String) extends IntegrityStatus

  // Règles immuables :
  // 1. Seules les écritures (append) sont autorisées
  // 2. Aucune modification ou suppression n'est possible
  // 3. Chaque entrée référence le hash de la précédente
  // 4. La chaîne de hash garantit l'intégrité
  // 5. L'ordre est préservé et vérifiable
}

// Implémentation avec Cassandra
class CassandraAppendOnlyLedger[F[_]: Async](
  session: CassandraSession,
  keyspace: String,
  table: String
) extends AppendOnlyLedger[F] {

  // Schéma Cassandra optimisé pour append-only
  /*
  CREATE TABLE banking_ledger (
    partition_key int,  // Partitionnement pour la scalabilité
    sequence_number bigint,
    entry_id text,
    timestamp timestamp,
    payload blob,
    hash text,
    previous_hash text,
    PRIMARY KEY ((partition_key), sequence_number)
  ) WITH CLUSTERING ORDER BY (sequence_number ASC);
  */

  private val partitionKey = 1 // Partition unique pour simplifier

  override def append(entry: LedgerEntry): F[AppendResult] = {
    for {
      latestOffset <- getLatestOffset
      expectedSequence = latestOffset.value + 1

      // Vérification de la séquence
      _ <- if (entry.sequenceNumber != expectedSequence) {
        Async[F].raiseError(SequenceNumberMismatch(expectedSequence, entry.sequenceNumber))
      } else {
        Async[F].unit
      }

      // Vérification du hash précédent
      previousEntry <- if (latestOffset.value > 0) {
        read(latestOffset, 1).map(_.headOption)
      } else {
        Async[F].pure(None)
      }

      _ <- previousEntry match {
        case Some(prev) if prev.hash != entry.previousHash =>
          Async[F].raiseError(HashChainBroken(prev.hash, entry.previousHash))
        case _ => Async[F].unit
      }

      // Insertion atomique
      result <- insertEntry(entry)

    } yield result
  }

  private def insertEntry(entry: LedgerEntry): F[AppendResult] = {
    val insertQuery = s"""
      INSERT INTO $keyspace.$table
      (partition_key, sequence_number, entry_id, timestamp, payload, hash, previous_hash)
      VALUES (?, ?, ?, ?, ?, ?, ?)
    """

    val stmt = session.prepare(insertQuery).bind(
      partitionKey.asInstanceOf[AnyRef],
      entry.sequenceNumber.asInstanceOf[AnyRef],
      entry.id.value,
      entry.timestamp.asInstanceOf[AnyRef],
      entry.payload,
      entry.hash,
      entry.previousHash
    )

    for {
      _ <- Async[F].fromFuture(Async[F].delay(session.executeAsync(stmt).toCompletableFuture))
      offset = Offset(entry.sequenceNumber)
    } yield AppendResult(entry.id, offset, entry.hash, entry.timestamp)
  }

  override def read(from: Offset, limit: Int): F[List[LedgerEntry]] = {
    val query = s"""
      SELECT sequence_number, entry_id, timestamp, payload, hash, previous_hash
      FROM $keyspace.$table
      WHERE partition_key = ? AND sequence_number >= ?
      ORDER BY sequence_number ASC
      LIMIT ?
    """

    for {
      resultSet <- Async[F].fromFuture(
        Async[F].delay(session.executeAsync(query, partitionKey.asInstanceOf[AnyRef],
                                           from.value.asInstanceOf[AnyRef],
                                           limit.asInstanceOf[AnyRef]).toCompletableFuture)
      )
      entries <- Async[F].delay {
        val iterator = resultSet.iterator()
        val entries = mutable.ListBuffer[LedgerEntry]()
        while (iterator.hasNext()) {
          val row = iterator.next()
          entries += deserializeEntry(row)
        }
        entries.toList
      }
    } yield entries
  }

  override def readRange(from: Offset, to: Offset): F[List[LedgerEntry]] = {
    val query = s"""
      SELECT sequence_number, entry_id, timestamp, payload, hash, previous_hash
      FROM $keyspace.$table
      WHERE partition_key = ? AND sequence_number >= ? AND sequence_number <= ?
      ORDER BY sequence_number ASC
    """

    for {
      resultSet <- Async[F].fromFuture(
        Async[F].delay(session.executeAsync(query, partitionKey.asInstanceOf[AnyRef],
                                           from.value.asInstanceOf[AnyRef],
                                           to.value.asInstanceOf[AnyRef]).toCompletableFuture)
      )
      entries <- Async[F].delay {
        val iterator = resultSet.iterator()
        val entries = mutable.ListBuffer[LedgerEntry]()
        while (iterator.hasNext()) {
          val row = iterator.next()
          entries += deserializeEntry(row)
        }
        entries.toList
      }
    } yield entries
  }

  override def getLatestOffset: F[Offset] = {
    val query = s"""
      SELECT sequence_number FROM $keyspace.$table
      WHERE partition_key = ?
      ORDER BY sequence_number DESC
      LIMIT 1
    """

    for {
      resultSet <- Async[F].fromFuture(
        Async[F].delay(session.executeAsync(query, partitionKey.asInstanceOf[AnyRef]).toCompletableFuture)
      )
      offset <- Async[F].delay {
        val iterator = resultSet.iterator()
        if (iterator.hasNext()) {
          Offset(iterator.next().getLong("sequence_number"))
        } else {
          Offset(0)
        }
      }
    } yield offset
  }

  override def verifyIntegrity(): F[IntegrityStatus] = {
    for {
      allEntries <- read(Offset(1), Int.MaxValue) // Lecture de toutes les entrées
      status <- verifyChainIntegrity(allEntries)
    } yield status
  }

  private def verifyChainIntegrity(entries: List[LedgerEntry]): F[IntegrityStatus] = {
    Async[F].delay {
      var previousHash = "0" * 64 // Hash initial

      for ((entry, index) <- entries.zipWithIndex) {
        // Vérification du hash précédent
        if (entry.previousHash != previousHash) {
          return IntegrityCompromised(Offset(entry.sequenceNumber),
                                    s"Hash chain broken at sequence ${entry.sequenceNumber}")
        }

        // Vérification du hash de l'entrée
        val expectedHash = calculateEntryHash(entry)
        if (entry.hash != expectedHash) {
          return IntegrityCompromised(Offset(entry.sequenceNumber),
                                    s"Entry hash mismatch at sequence ${entry.sequenceNumber}")
        }

        previousHash = entry.hash
      }

      IntegrityValid
    }
  }

  private def calculateEntryHash(entry: LedgerEntry): String = {
    val data = entry.entryId.value + entry.sequenceNumber + entry.timestamp.toString +
               entry.payload.map(_.toChar).mkString + entry.previousHash
    sha256(data)
  }

  private def deserializeEntry(row: Row): LedgerEntry = {
    // Reconstruction de l'entrée depuis Cassandra
    val sequenceNumber = row.getLong("sequence_number")
    val entryId = EntryId(row.getString("entry_id"))
    val timestamp = row.getInstant("timestamp")
    val payload = row.getByteBuffer("payload").array()
    val hash = row.getString("hash")
    val previousHash = row.getString("previous_hash")

    LedgerEntryImpl(entryId, sequenceNumber, timestamp, payload, hash, previousHash)
  }

  private def sha256(data: String): String = {
    val digest = MessageDigest.getInstance("SHA-256")
    digest.digest(data.getBytes("UTF-8")).map("%02x".format(_)).mkString
  }
}
```

#### Chaînage cryptographique et proofs

```scala
// Chaînage cryptographique avancé
object CryptographicChaining {

  // Preuve d'intégrité avec Merkle trees
  class MerkleTreeLedger[F[_]: Async](
    underlying: AppendOnlyLedger[F],
    blockSize: Int = 1024
  ) extends AppendOnlyLedger[F] {

    private var currentBlock = mutable.ListBuffer[LedgerEntry]()
    private var blockRoots = List[String]()

    override def append(entry: LedgerEntry): F[AppendResult] = {
      for {
        result <- underlying.append(entry)
        _ <- Async[F].delay {
          currentBlock += entry

          // Création d'un nouveau bloc si nécessaire
          if (currentBlock.size >= blockSize) {
            val blockRoot = buildMerkleRoot(currentBlock.toList)
            blockRoots = blockRoot :: blockRoots
            currentBlock.clear()
          }
        }
      } yield result
    }

    override def read(from: Offset, limit: Int): F[List[LedgerEntry]] = {
      underlying.read(from, limit)
    }

    override def readRange(from: Offset, to: Offset): F[List[LedgerEntry]] = {
      underlying.readRange(from, to)
    }

    override def getLatestOffset: F[Offset] = {
      underlying.getLatestOffset
    }

    override def verifyIntegrity(): F[IntegrityStatus] = {
      underlying.verifyIntegrity()
    }

    // Construction de la racine Merkle
    private def buildMerkleRoot(entries: List[LedgerEntry]): String = {
      val hashes = entries.map(_.hash)
      buildMerkleTree(hashes)
    }

    private def buildMerkleTree(hashes: List[String]): String = {
      if (hashes.isEmpty) return ""
      if (hashes.size == 1) return hashes.head

      val pairedHashes = hashes.grouped(2).map {
        case List(a, b) => sha256(a + b)
        case List(a) => sha256(a + a) // Hash dupliqué pour les impairs
      }.toList

      buildMerkleTree(pairedHashes)
    }

    // Vérification d'appartenance à un bloc
    def generateMerkleProof(entry: LedgerEntry): MerkleProof = {
      // Génération de la preuve d'appartenance
      val blockIndex = findBlockForEntry(entry)
      val blockEntries = getEntriesForBlock(blockIndex)
      val entryIndex = blockEntries.indexOf(entry)

      MerkleProof(
        entry = entry,
        blockIndex = blockIndex,
        entryIndex = entryIndex,
        merklePath = calculateMerklePath(blockEntries.map(_.hash), entryIndex),
        blockRoot = blockRoots(blockIndex)
      )
    }

    def verifyMerkleProof(proof: MerkleProof): Boolean = {
      val entryHash = proof.entry.hash
      val computedRoot = applyMerklePath(entryHash, proof.merklePath)

      computedRoot == proof.blockRoot
    }

    private def calculateMerklePath(hashes: List[String], targetIndex: Int): List[(String, Boolean)] = {
      // Calcul du chemin Merkle pour prouver l'appartenance
      var currentHashes = hashes
      var currentIndex = targetIndex
      var path = List[(String, Boolean)]()

      while (currentHashes.size > 1) {
        val isRight = currentIndex % 2 == 1
        val pairIndex = currentIndex / 2

        if (isRight) {
          // Frère gauche
          val leftSibling = currentHashes(currentIndex - 1)
          path = (leftSibling, false) :: path
        } else if (currentIndex + 1 < currentHashes.size) {
          // Frère droite
          val rightSibling = currentHashes(currentIndex + 1)
          path = (rightSibling, true) :: path
        }

        // Passage au niveau supérieur
        currentHashes = currentHashes.grouped(2).map {
          case List(a, b) => sha256(a + b)
          case List(a) => sha256(a + a)
        }.toList

        currentIndex = pairIndex
      }

      path
    }

    private def applyMerklePath(entryHash: String, path: List[(String, Boolean)]): String = {
      path.foldLeft(entryHash) { case (currentHash, (sibling, isRight)) =>
        if (isRight) {
          sha256(currentHash + sibling)
        } else {
          sha256(sibling + currentHash)
        }
      }
    }
  }

  // Zero-Knowledge Proofs pour la confidentialité
  object ZeroKnowledgeProofs {

    // Preuve de validité sans révéler les détails
    case class ZKProof(
      commitment: String,    // Engagement cryptographique
      proof: String,         // Preuve ZK
      publicInputs: List[String] // Entrées publiques
    )

    class ConfidentialLedger[F[_]: Async](
      underlying: AppendOnlyLedger[F],
      zkSystem: ZKSnarkSystem
    ) extends AppendOnlyLedger[F] {

      override def append(entry: LedgerEntry): F[AppendResult] = {
        // Création d'une preuve ZK de validité
        val zkProof = generateZKProof(entry)

        // Ajout de l'entrée avec preuve
        val confidentialEntry = entry.copy(
          payload = zkProof.commitment.getBytes("UTF-8")
        )

        for {
          result <- underlying.append(confidentialEntry)
          // Stockage séparé de la preuve
          _ <- storeZKProof(result.entryId, zkProof)
        } yield result
      }

      override def read(from: Offset, limit: Int): F[List[LedgerEntry]] = {
        underlying.read(from, limit)
      }

      override def readRange(from: Offset, to: Offset): F[List[LedgerEntry]] = {
        underlying.readRange(from, to)
      }

      override def getLatestOffset: F[Offset] = {
        underlying.getLatestOffset
      }

      override def verifyIntegrity(): F[IntegrityStatus] = {
        underlying.verifyIntegrity()
      }

      private def generateZKProof(entry: LedgerEntry): ZKProof = {
        // Génération d'une preuve ZK que l'entrée est valide
        // sans révéler le contenu
        val commitment = commitToEntry(entry)
        val proof = zkSystem.prove(
          circuit = "validTransaction",
          privateInputs = Map("transactionData" -> entry.payload),
          publicInputs = List(entry.hash, entry.previousHash)
        )

        ZKProof(commitment, proof, List(entry.hash, entry.previousHash))
      }

      private def commitToEntry(entry: LedgerEntry): String = {
        // Commitment cryptographique
        val data = entry.payload.map(_.toChar).mkString
        val salt = generateSalt()
        sha256(data + salt)
      }

      private def storeZKProof(entryId: EntryId, proof: ZKProof): F[Unit] = {
        // Stockage sécurisé des preuves ZK
        Async[F].unit // Implémentation spécifique
      }

      def verifyTransactionConfidentially(
        entryId: EntryId,
        publicInputs: List[String]
      ): F[Boolean] = {
        for {
          proof <- getZKProof(entryId)
          isValid <- Async[F].delay {
            zkSystem.verify(
              proof = proof.proof,
              publicInputs = publicInputs
            )
          }
        } yield isValid
      }
    }
  }
}

// Classes de données
case class Offset(value: Long) extends Ordered[Offset] {
  def compare(that: Offset): Int = value.compare(that.value)
  def next: Offset = Offset(value + 1)
}

case class EntryId(value: String)

case class LedgerEntryImpl(
  id: EntryId,
  sequenceNumber: Long,
  timestamp: Instant,
  payload: Array[Byte],
  hash: String,
  previousHash: String
) extends LedgerEntry

case class MerkleProof(
  entry: LedgerEntry,
  blockIndex: Int,
  entryIndex: Int,
  merklePath: List[(String, Boolean)],
  blockRoot: String
)

// Exceptions
case class SequenceNumberMismatch(expected: Long, actual: Long) extends Exception(
  s"Sequence number mismatch: expected $expected, got $actual"
)

case class HashChainBroken(expected: String, actual: String) extends Exception(
  s"Hash chain broken: expected $expected, got $actual"
)
```

### Stratégies de snapshot pour les performances

#### Snapshots périodiques et reconstruction optimisée

```scala
// Système de snapshots pour optimiser les performances
object SnapshotStrategies {

  // Types de snapshots
  sealed trait SnapshotStrategy {
    def shouldSnapshot(currentOffset: Offset, lastSnapshot: Option[SnapshotMetadata]): Boolean
  }

  case class PeriodicSnapshot(interval: Duration) extends SnapshotStrategy {
    override def shouldSnapshot(currentOffset: Offset, lastSnapshot: Option[SnapshotMetadata]): Boolean = {
      lastSnapshot.forall { snapshot =>
        Instant.now().isAfter(snapshot.timestamp.plus(interval))
      }
    }
  }

  case class SizeBasedSnapshot(maxEntries: Long) extends SnapshotStrategy {
    override def shouldSnapshot(currentOffset: Offset, lastSnapshot: Option[SnapshotMetadata]): Boolean = {
      lastSnapshot.forall { snapshot =>
        currentOffset.value - snapshot.offset.value >= maxEntries
      }
    }
  }

  case class AdaptiveSnapshot(
    minInterval: Duration,
    maxInterval: Duration,
    sizeThreshold: Long,
    activityThreshold: Double
  ) extends SnapshotStrategy {
    override def shouldSnapshot(currentOffset: Offset, lastSnapshot: Option[SnapshotMetadata]): Boolean = {
      lastSnapshot.forall { snapshot =>
        val timeSinceLast = Duration.between(snapshot.timestamp, Instant.now())
        val entriesSinceLast = currentOffset.value - snapshot.offset.value

        // Snapshot si seuil de taille atteint
        entriesSinceLast >= sizeThreshold ||
        // Ou si interval minimum écoulé et activité élevée
        (timeSinceLast >= minInterval && entriesSinceLast >= sizeThreshold / 2) ||
        // Ou si interval maximum écoulé
        timeSinceLast >= maxInterval
      }
    }
  }

  // Métadonnées du snapshot
  case class SnapshotMetadata(
    snapshotId: SnapshotId,
    offset: Offset,
    timestamp: Instant,
    hash: String,
    size: Long,
    strategy: String
  )

  // Store de snapshots
  trait SnapshotStore[F[_]] {
    def saveSnapshot(metadata: SnapshotMetadata, data: Array[Byte]): F[Unit]
    def loadSnapshot(snapshotId: SnapshotId): F[Option[(SnapshotMetadata, Array[Byte])]]
    def listSnapshots: F[List[SnapshotMetadata]]
    def deleteSnapshot(snapshotId: SnapshotId): F[Unit]
  }

  // Gestionnaire de snapshots
  class SnapshotManager[F[_]: Async](
    ledger: AppendOnlyLedger[F],
    snapshotStore: SnapshotStore[F],
    strategy: SnapshotStrategy
  ) {

    def processAppend(entry: LedgerEntry): F[AppendResult] = {
      for {
        result <- ledger.append(entry)
        _ <- checkAndCreateSnapshot(result.offset)
      } yield result
    }

    private def checkAndCreateSnapshot(currentOffset: Offset): F[Unit] = {
      for {
        latestSnapshot <- getLatestSnapshot
        shouldCreate <- Async[F].pure(strategy.shouldSnapshot(currentOffset, latestSnapshot))

        _ <- if (shouldCreate) {
          createSnapshot(currentOffset)
        } else {
          Async[F].unit
        }
      } yield ()
    }

    private def createSnapshot(atOffset: Offset): F[Unit] = {
      for {
        // Lecture des entrées depuis le dernier snapshot
        latestSnapshot <- getLatestSnapshot
        fromOffset = latestSnapshot.map(_.offset.next).getOrElse(Offset(1))

        entries <- ledger.readRange(fromOffset, atOffset)

        // Construction de l'état du snapshot
        snapshotData = buildSnapshotState(entries)

        // Création des métadonnées
        snapshotId = SnapshotId.generate()
        metadata = SnapshotMetadata(
          snapshotId = snapshotId,
          offset = atOffset,
          timestamp = Instant.now(),
          hash = calculateSnapshotHash(snapshotData),
          size = snapshotData.length,
          strategy = strategy.getClass.getSimpleName
        )

        // Sauvegarde du snapshot
        _ <- snapshotStore.saveSnapshot(metadata, snapshotData)

        // Nettoyage des anciens snapshots
        _ <- cleanupOldSnapshots()

      } yield ()
    }

    private def buildSnapshotState(entries: List[LedgerEntry]): Array[Byte] = {
      // Construction de l'état actuel depuis les entrées
      // Par exemple : reconstruction des soldes de compte, positions, etc.
      val state = mutable.Map[String, Array[Byte]]()

      entries.foreach { entry =>
        // Application de chaque entrée à l'état
        updateState(state, entry)
      }

      // Sérialisation de l'état
      serializeState(state.toMap)
    }

    private def updateState(state: mutable.Map[String, Array[Byte]], entry: LedgerEntry): Unit = {
      // Logique métier pour mettre à jour l'état
      // Par exemple : mise à jour des soldes, positions, etc.
      val key = extractStateKey(entry)
      val currentValue = state.getOrElse(key, Array.empty[Byte])
      val newValue = applyEntryToState(currentValue, entry.payload)
      state.put(key, newValue)
    }

    private def extractStateKey(entry: LedgerEntry): String = {
      // Extraction de la clé d'état depuis l'entrée
      // Par exemple : "account:12345:balance"
      new String(entry.payload.take(100), "UTF-8").split(":")(0)
    }

    private def applyEntryToState(currentState: Array[Byte], entryData: Array[Byte]): Array[Byte] = {
      // Application de l'entrée à l'état existant
      // Logique métier spécifique
      entryData // Simplifié
    }

    private def serializeState(state: Map[String, Array[Byte]]): Array[Byte] = {
      // Sérialisation de l'état complet
      val json = state.map { case (k, v) =>
        s""""$k":"${Base64.getEncoder.encodeToString(v)}""""
      }.mkString("{", ",", "}")

      json.getBytes("UTF-8")
    }

    private def calculateSnapshotHash(data: Array[Byte]): String = {
      val digest = MessageDigest.getInstance("SHA-256")
      digest.digest(data).map("%02x".format(_)).mkString
    }

    private def getLatestSnapshot: F[Option[SnapshotMetadata]] = {
      for {
        snapshots <- snapshotStore.listSnapshots
        latest = snapshots.maxByOption(_.offset)
      } yield latest
    }

    private def cleanupOldSnapshots(): F[Unit] = {
      for {
        snapshots <- snapshotStore.listSnapshots
        // Garder seulement les 10 snapshots les plus récents
        toDelete = snapshots.sortBy(_.timestamp).reverse.drop(10)
        _ <- toDelete.traverse(snapshot => snapshotStore.deleteSnapshot(snapshot.snapshotId))
      } yield ()
    }
  }

  // Reconstruction optimisée avec snapshots
  class SnapshotBasedReconstructor[F[_]: Async](
    ledger: AppendOnlyLedger[F],
    snapshotStore: SnapshotStore[F]
  ) {

    def reconstructState(atOffset: Option[Offset] = None): F[Map[String, Array[Byte]]] = {
      for {
        targetOffset <- atOffset.map(Async[F].pure).getOrElse(ledger.getLatestOffset)

        // Recherche du snapshot le plus proche
        snapshot <- findClosestSnapshot(targetOffset)

        initialState <- snapshot match {
          case Some((metadata, data)) =>
            Async[F].pure(deserializeState(data))
          case None =>
            Async[F].pure(Map.empty[String, Array[Byte]])
        }

        // Lecture des entrées depuis le snapshot
        fromOffset = snapshot.map(_._1.offset.next).getOrElse(Offset(1))
        entries <- ledger.readRange(fromOffset, targetOffset)

        // Application des entrées à l'état
        finalState <- Async[F].delay {
          entries.foldLeft(initialState) { (state, entry) =>
            val key = extractStateKey(entry)
            val currentValue = state.getOrElse(key, Array.empty[Byte])
            val newValue = applyEntryToState(currentValue, entry.payload)
            state.updated(key, newValue)
          }
        }

      } yield finalState
    }

    private def findClosestSnapshot(targetOffset: Offset): F[Option[(SnapshotMetadata, Array[Byte])]] = {
      for {
        snapshots <- snapshotStore.listSnapshots
        validSnapshots = snapshots.filter(_.offset.value <= targetOffset.value)
        closest = validSnapshots.maxByOption(_.offset)

        result <- closest match {
          case Some(metadata) =>
            snapshotStore.loadSnapshot(metadata.snapshotId)
          case None =>
            Async[F].pure(None)
        }
      } yield result
    }

    // Méthodes utilitaires (identiques à celles du SnapshotManager)
    private def deserializeState(data: Array[Byte]): Map[String, Array[Byte]] = {
      val json = new String(data, "UTF-8")
      // Parsing JSON simplifié
      Map.empty[String, Array[Byte]]
    }

    private def extractStateKey(entry: LedgerEntry): String = {
      new String(entry.payload.take(100), "UTF-8").split(":")(0)
    }

    private def applyEntryToState(currentState: Array[Byte], entryData: Array[Byte]): Array[Byte] = {
      entryData
    }
  }
}

// Classes supplémentaires
case class SnapshotId(value: String)
object SnapshotId {
  def generate(): SnapshotId = SnapshotId(java.util.UUID.randomUUID().toString)
}
```

### Compression et optimisation du stockage

```scala
// Optimisations de stockage pour le ledger append-only
object LedgerStorageOptimization {

  // Compression des entrées
  object CompressionStrategies {

    sealed trait CompressionAlgorithm {
      def compress(data: Array[Byte]): Array[Byte]
      def decompress(data: Array[Byte]): Array[Byte]
    }

    case object LZ4Compression extends CompressionAlgorithm {
      private val compressor = LZ4Factory.fastestInstance()

      override def compress(data: Array[Byte]): Array[Byte] = {
        val inputStream = new ByteArrayInputStream(data)
        val outputStream = new ByteArrayOutputStream()
        val compressingStream = compressor.createCompressorInputStream(inputStream)

        val buffer = new Array[Byte](8192)
        var bytesRead = compressingStream.read(buffer)
        while (bytesRead != -1) {
          outputStream.write(buffer, 0, bytesRead)
          bytesRead = compressingStream.read(buffer)
        }

        outputStream.toByteArray()
      }

      override def decompress(data: Array[Byte]): Array[Byte] = {
        val inputStream = new ByteArrayInputStream(data)
        val outputStream = new ByteArrayOutputStream()
        val decompressingStream = compressor.createDecompressorInputStream(inputStream)

        val buffer = new Array[Byte](8192)
        var bytesRead = decompressingStream.read(buffer)
        while (bytesRead != -1) {
          outputStream.write(buffer, 0, bytesRead)
          bytesRead = decompressingStream.read(buffer)
        }

        outputStream.toByteArray()
      }
    }

    case object ZstdCompression extends CompressionAlgorithm {
      private val compressor = ZstdFactory.fastestInstance()

      override def compress(data: Array[Byte]): Array[Byte] = {
        compressor.compress(data)
      }

      override def decompress(data: Array[Byte]): Array[Byte] = {
        compressor.decompress(data)
      }
    }

    // Compression adaptative basée sur le type d'entrée
    case class AdaptiveCompression(
      lz4Threshold: Int = 1024,
      zstdThreshold: Int = 10240
    ) extends CompressionAlgorithm {

      override def compress(data: Array[Byte]): Array[Byte] = {
        data.length match {
          case len if len < lz4Threshold => data // Pas de compression
          case len if len < zstdThreshold => LZ4Compression.compress(data)
          case _ => ZstdCompression.compress(data)
        }
      }

      override def decompress(data: Array[Byte]): Array[Byte] = {
        // La logique de décompression doit être stockée avec les données
        // Ici, on essaie les différentes méthodes
        try {
          LZ4Compression.decompress(data)
        } catch {
          case _: Exception =>
            try {
              ZstdCompression.decompress(data)
            } catch {
              case _: Exception => data // Données non compressées
            }
        }
      }
    }
  }

  // Ledger avec compression
  class CompressedAppendOnlyLedger[F[_]: Async](
    underlying: AppendOnlyLedger[F],
    compression: CompressionStrategies.CompressionAlgorithm
  ) extends AppendOnlyLedger[F] {

    override def append(entry: LedgerEntry): F[AppendResult] = {
      val compressedEntry = entry.copy(
        payload = compression.compress(entry.payload)
      )
      underlying.append(compressedEntry)
    }

    override def read(from: Offset, limit: Int): F[List[LedgerEntry]] = {
      for {
        compressedEntries <- underlying.read(from, limit)
        decompressedEntries <- Async[F].delay {
          compressedEntries.map { entry =>
            entry.copy(
              payload = compression.decompress(entry.payload)
            )
          }
        }
      } yield decompressedEntries
    }

    override def readRange(from: Offset, to: Offset): F[List[LedgerEntry]] = {
      for {
        compressedEntries <- underlying.readRange(from, to)
        decompressedEntries <- Async[F].delay {
          compressedEntries.map { entry =>
            entry.copy(
              payload = compression.decompress(entry.payload)
            )
          }
        }
      } yield decompressedEntries
    }

    override def getLatestOffset: F[Offset] = {
      underlying.getLatestOffset
    }

    override def verifyIntegrity(): F[IntegrityStatus] = {
      underlying.verifyIntegrity()
    }
  }

  // Archivage et tiering du stockage
  object StorageTiering {

    sealed trait StorageTier {
      def name: String
      def retentionPeriod: Duration
      def accessLatency: Duration
      def costPerGB: BigDecimal
    }

    case object HotStorage extends StorageTier {
      val name = "hot"
      val retentionPeriod = Duration.ofDays(90)
      val accessLatency = Duration.ofMillis(10)
      val costPerGB = BigDecimal(0.10)
    }

    case object WarmStorage extends StorageTier {
      val name = "warm"
      val retentionPeriod = Duration.ofDays(365)
      val accessLatency = Duration.ofMillis(100)
      val costPerGB = BigDecimal(0.05)
    }

    case object ColdStorage extends StorageTier {
      val name = "cold"
      val retentionPeriod = Duration.ofDays(2555) // 7 ans
      val accessLatency = Duration.ofSeconds(10)
      val costPerGB = BigDecimal(0.01)
    }

    class TieredLedger[F[_]: Async](
      hotLedger: AppendOnlyLedger[F],
      warmLedger: AppendOnlyLedger[F],
      coldLedger: AppendOnlyLedger[F]
    ) extends AppendOnlyLedger[F] {

      private val tieringStrategy = new TimeBasedTiering()

      override def append(entry: LedgerEntry): F[AppendResult] = {
        hotLedger.append(entry)
      }

      override def read(from: Offset, limit: Int): F[List[LedgerEntry]] = {
        // Lecture depuis le tier approprié
        getTierForOffset(from).read(from, limit)
      }

      override def readRange(from: Offset, to: Offset): F[List[LedgerEntry]] = {
        getTierForOffset(from).readRange(from, to)
      }

      override def getLatestOffset: F[Offset] = {
        hotLedger.getLatestOffset
      }

      override def verifyIntegrity(): F[IntegrityStatus] = {
        // Vérification d'intégrité sur tous les tiers
        for {
          hotStatus <- hotLedger.verifyIntegrity()
          warmStatus <- warmLedger.verifyIntegrity()
          coldStatus <- coldLedger.verifyIntegrity()
        } yield combineIntegrityStatus(hotStatus, warmStatus, coldStatus)
      }

      private def getTierForOffset(offset: Offset): AppendOnlyLedger[F] = {
        tieringStrategy.getTierForOffset(offset)
      }

      private def combineIntegrityStatus(
        hot: IntegrityStatus,
        warm: IntegrityStatus,
        cold: IntegrityStatus
      ): IntegrityStatus = {
        (hot, warm, cold) match {
          case (IntegrityValid, IntegrityValid, IntegrityValid) => IntegrityValid
          case (IntegrityCompromised(at, reason), _, _) => IntegrityCompromised(at, s"Hot storage: $reason")
          case (_, IntegrityCompromised(at, reason), _) => IntegrityCompromised(at, s"Warm storage: $reason")
          case (_, _, IntegrityCompromised(at, reason)) => IntegrityCompromised(at, s"Cold storage: $reason")
        }
      }
    }

    class TimeBasedTiering {

      def getTierForOffset(offset: Offset): AppendOnlyLedger[F] = {
        // Logique de détermination du tier basée sur l'âge de l'offset
        // Implémentation simplifiée
        hotLedger // Par défaut
      }

      def migrateToNextTier(): F[Unit] = {
        // Migration automatique des données vers les tiers inférieurs
        Async[F].unit
      }
    }
  }
}
```

Cette architecture de ledger append-only avec stratégies de snapshot transforme les systèmes financiers en mémoires immuables capables de résister aux pannes, aux corruptions et aux attaques, tout en offrant des performances optimales grâce à la compression et au tiering du stockage. Le chapitre suivant explorera les mécanismes de règlement et de clearing des transactions financières.
