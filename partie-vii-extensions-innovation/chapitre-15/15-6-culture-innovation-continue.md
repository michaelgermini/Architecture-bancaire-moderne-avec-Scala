# 15.6. Culture d'innovation continue

## L'évolution perpétuelle : innover pour survivre

Dans un environnement bancaire en constante évolution, l'innovation n'est pas un événement ponctuel mais une culture continue. Une culture d'innovation permet aux équipes d'expérimenter, d'apprendre et d'évoluer constamment, transformant les défis en opportunités.

### Framework d'innovation

Framework pour favoriser l'innovation continue :

```scala
package com.bank.innovation.framework

import cats.effect.IO
import java.time.Instant

// Framework d'innovation
class InnovationFramework(
  ideaRepository: IdeaRepository,
  experimentRunner: ExperimentRunner,
  learningTracker: LearningTracker
) {

  // Processus d'innovation complet
  def innovate(idea: InnovationIdea): IO[InnovationResult] = {
    for {
      // 1. Soumettre l'idée
      submittedIdea <- submitIdea(idea)
      
      // 2. Évaluer l'idée
      evaluation <- evaluateIdea(submittedIdea)
      
      // 3. Si approuvée, créer un prototype
      prototype <- if (evaluation.approved) {
        createPrototype(submittedIdea)
      } else {
        IO.raiseError(new IdeaNotApprovedException())
      }
      
      // 4. Expérimenter
      experimentResult <- runExperiment(prototype)
      
      // 5. Apprendre et itérer
      learning <- extractLearning(experimentResult)
      
      // 6. Décider : scale, pivot ou kill
      decision <- makeDecision(experimentResult, learning)
      
    } yield InnovationResult(
      idea = submittedIdea,
      prototype = prototype,
      experiment = experimentResult,
      learning = learning,
      decision = decision
    )
  }

  // Soumettre une idée
  private def submitIdea(idea: InnovationIdea): IO[SubmittedIdea] = {
    ideaRepository.save(idea).map { saved =>
      SubmittedIdea(
        id = saved.id,
        idea = idea,
        submittedAt = Instant.now(),
        status = IdeaStatus.Submitted
      )
    }
  }

  // Évaluer une idée
  private def evaluateIdea(idea: SubmittedIdea): IO[IdeaEvaluation] = {
    IO {
      IdeaEvaluation(
        approved = idea.idea.potentialImpact > 7 && idea.idea.feasibility > 6,
        score = calculateScore(idea.idea),
        feedback = generateFeedback(idea.idea)
      )
    }
  }

  // Créer un prototype
  private def createPrototype(idea: SubmittedIdea): IO[Prototype] = {
    IO {
      Prototype(
        ideaId = idea.id,
        description = idea.idea.description,
        technology = selectTechnology(idea.idea),
        estimatedEffort = estimateEffort(idea.idea),
        createdAt = Instant.now()
      )
    }
  }

  // Exécuter une expérience
  private def runExperiment(prototype: Prototype): IO[ExperimentResult] = {
    experimentRunner.run(
      Experiment(
        prototype = prototype,
        hypothesis = prototype.hypothesis,
        metrics = prototype.successMetrics,
        duration = Duration.ofWeeks(2)
      )
    )
  }

  // Extraire les apprentissages
  private def extractLearning(result: ExperimentResult): IO[Learning] = {
    IO {
      Learning(
        whatWorked = result.positiveFindings,
        whatDidntWork = result.negativeFindings,
        surprises = result.unexpectedResults,
        recommendations = generateRecommendations(result)
      )
    }
  }

  // Prendre une décision
  private def makeDecision(
    result: ExperimentResult,
    learning: Learning
  ): IO[InnovationDecision] = {
    IO {
      if (result.successMetricsMet) {
        InnovationDecision.Scale
      } else if (learning.recommendations.nonEmpty) {
        InnovationDecision.Pivot(learning.recommendations.head)
      } else {
        InnovationDecision.Kill
      }
    }
  }

  private def calculateScore(idea: InnovationIdea): Double = {
    (idea.potentialImpact + idea.feasibility + idea.alignmentWithStrategy) / 3.0
  }

  private def generateFeedback(idea: InnovationIdea): String = {
    s"Potential impact: ${idea.potentialImpact}/10, Feasibility: ${idea.feasibility}/10"
  }

  private def selectTechnology(idea: InnovationIdea): String = {
    "Scala + Akka" // Simplifié
  }

  private def estimateEffort(idea: InnovationIdea): Duration = {
    Duration.ofWeeks(4)
  }

  private def generateRecommendations(result: ExperimentResult): List[String] = {
    if (!result.successMetricsMet) {
      List("Consider adjusting the approach", "Gather more user feedback")
    } else {
      Nil
    }
  }
}

case class InnovationIdea(
  title: String,
  description: String,
  potentialImpact: Int, // 1-10
  feasibility: Int, // 1-10
  alignmentWithStrategy: Int, // 1-10
  submittedBy: String
)

case class SubmittedIdea(
  id: String,
  idea: InnovationIdea,
  submittedAt: Instant,
  status: IdeaStatus
)

sealed trait IdeaStatus
object IdeaStatus {
  case object Submitted extends IdeaStatus
  case object Evaluating extends IdeaStatus
  case object Approved extends IdeaStatus
  case object Rejected extends IdeaStatus
  case object Prototyping extends IdeaStatus
  case object Experimenting extends IdeaStatus
  case object Scaled extends IdeaStatus
  case object Killed extends IdeaStatus
}

case class IdeaEvaluation(
  approved: Boolean,
  score: Double,
  feedback: String
)

case class Prototype(
  ideaId: String,
  description: String,
  technology: String,
  estimatedEffort: Duration,
  hypothesis: String = "",
  successMetrics: List[String] = Nil,
  createdAt: Instant
)

case class Experiment(
  prototype: Prototype,
  hypothesis: String,
  metrics: List[String],
  duration: Duration
)

case class ExperimentResult(
  successMetricsMet: Boolean,
  positiveFindings: List[String],
  negativeFindings: List[String],
  unexpectedResults: List[String]
)

case class Learning(
  whatWorked: List[String],
  whatDidntWork: List[String],
  surprises: List[String],
  recommendations: List[String]
)

sealed trait InnovationDecision
object InnovationDecision {
  case object Scale extends InnovationDecision
  case class Pivot(recommendation: String) extends InnovationDecision
  case object Kill extends InnovationDecision
}

case class InnovationResult(
  idea: SubmittedIdea,
  prototype: Prototype,
  experiment: ExperimentResult,
  learning: Learning,
  decision: InnovationDecision
)

class IdeaNotApprovedException extends Exception("Idea not approved")
```

### Time-boxed innovation

Allouer du temps dédié à l'innovation :

```scala
package com.bank.innovation.timeboxed

import cats.effect.IO
import java.time.{Duration, Instant}

// Innovation time-boxed (ex: 20% du temps)
class TimeBoxedInnovation(
  allocationPercentage: Double = 0.2 // 20% du temps
) {

  // Allouer du temps d'innovation
  def allocateInnovationTime(teamMember: TeamMember): IO[InnovationTimeAllocation] = {
    IO {
      val weeklyHours = 40
      val innovationHours = (weeklyHours * allocationPercentage).toInt
      
      InnovationTimeAllocation(
        teamMember = teamMember,
        weeklyHours = innovationHours,
        projects = List.empty,
        allocatedAt = Instant.now()
      )
    }
  }

  // Suivre le temps d'innovation
  def trackInnovationTime(
    allocation: InnovationTimeAllocation,
    timeSpent: Duration
  ): IO[Unit] = {
    IO {
      // Enregistrer le temps passé sur l'innovation
      timeTracker.record(allocation.teamMember, timeSpent, ActivityType.Innovation)
    }
  }
}

case class TeamMember(
  id: String,
  name: String,
  role: String
)

case class InnovationTimeAllocation(
  teamMember: TeamMember,
  weeklyHours: Int,
  projects: List[InnovationProject],
  allocatedAt: Instant
)

sealed trait ActivityType
object ActivityType {
  case object Innovation extends ActivityType
  case object Development extends ActivityType
  case object Maintenance extends ActivityType
}
```

### Hackathons et innovation days

Organiser des événements d'innovation :

```scala
package com.bank.innovation.events

import cats.effect.IO
import java.time.{Duration, Instant}

// Organisateur d'événements d'innovation
class InnovationEventOrganizer(
  eventRepository: EventRepository
) {

  // Organiser un hackathon
  def organizeHackathon(
    theme: String,
    duration: Duration = Duration.ofDays(2)
  ): IO[Hackathon] = {
    IO {
      Hackathon(
        id = generateId(),
        theme = theme,
        startDate = Instant.now(),
        endDate = Instant.now().plus(duration),
        participants = List.empty,
        projects = List.empty,
        prizes = List(
          Prize("Best Innovation", 5000),
          Prize("Best Technical Solution", 3000),
          Prize("Best Business Impact", 2000)
        )
      )
    }
  }

  // Enregistrer un projet de hackathon
  def registerProject(
    hackathon: Hackathon,
    project: HackathonProject
  ): IO[Hackathon] = {
    IO {
      hackathon.copy(projects = hackathon.projects :+ project)
    }
  }

  // Évaluer les projets
  def evaluateProjects(hackathon: Hackathon): IO[List[ProjectEvaluation]] = {
    IO {
      hackathon.projects.map { project =>
        ProjectEvaluation(
          project = project,
          innovationScore = evaluateInnovation(project),
          technicalScore = evaluateTechnical(project),
          businessScore = evaluateBusiness(project),
          totalScore = calculateTotalScore(project)
        )
      }.sortBy(-_.totalScore)
    }
  }

  private def evaluateInnovation(project: HackathonProject): Double = {
    // Évaluer l'aspect innovation
    8.5
  }

  private def evaluateTechnical(project: HackathonProject): Double = {
    // Évaluer l'aspect technique
    7.5
  }

  private def evaluateBusiness(project: HackathonProject): Double = {
    // Évaluer l'impact business
    8.0
  }

  private def calculateTotalScore(project: HackathonProject): Double = {
    evaluateInnovation(project) * 0.4 + 
    evaluateTechnical(project) * 0.3 + 
    evaluateBusiness(project) * 0.3
  }

  private def generateId(): String = {
    s"hackathon-${Instant.now().toEpochMilli}"
  }
}

case class Hackathon(
  id: String,
  theme: String,
  startDate: Instant,
  endDate: Instant,
  participants: List[TeamMember],
  projects: List[HackathonProject],
  prizes: List[Prize]
)

case class HackathonProject(
  name: String,
  team: List[TeamMember],
  description: String,
  technology: String,
  demoUrl: Option[String]
)

case class Prize(
  category: String,
  amount: Int
)

case class ProjectEvaluation(
  project: HackathonProject,
  innovationScore: Double,
  technicalScore: Double,
  businessScore: Double,
  totalScore: Double
)
```

### Partage de connaissances

Faciliter le partage de connaissances :

```scala
package com.bank.innovation.knowledge

import cats.effect.IO
import java.time.Instant

// Gestionnaire de connaissances
class KnowledgeManager(
  knowledgeBase: KnowledgeBase,
  learningSessions: LearningSessionOrganizer
) {

  // Partager une connaissance
  def shareKnowledge(knowledge: Knowledge): IO[KnowledgeArticle] = {
    IO {
      KnowledgeArticle(
        id = generateId(),
        title = knowledge.title,
        content = knowledge.content,
        author = knowledge.author,
        tags = knowledge.tags,
        createdAt = Instant.now(),
        views = 0,
        likes = 0
      )
    }.flatMap { article =>
      knowledgeBase.save(article).map(_ => article)
    }
  }

  // Organiser une session d'apprentissage
  def organizeLearningSession(
    topic: String,
    presenter: TeamMember,
    format: LearningFormat
  ): IO[LearningSession] = {
    IO {
      LearningSession(
        id = generateId(),
        topic = topic,
        presenter = presenter,
        format = format,
        scheduledDate = Instant.now().plus(Duration.ofDays(7)),
        attendees = List.empty
      )
    }
  }

  // Rechercher des connaissances
  def searchKnowledge(query: String): IO[List[KnowledgeArticle]] = {
    knowledgeBase.search(query)
  }

  private def generateId(): String = {
    s"knowledge-${Instant.now().toEpochMilli}"
  }
}

case class Knowledge(
  title: String,
  content: String,
  author: TeamMember,
  tags: List[String]
)

case class KnowledgeArticle(
  id: String,
  title: String,
  content: String,
  author: TeamMember,
  tags: List[String],
  createdAt: Instant,
  views: Int,
  likes: Int
)

case class LearningSession(
  id: String,
  topic: String,
  presenter: TeamMember,
  format: LearningFormat,
  scheduledDate: Instant,
  attendees: List[TeamMember]
)

sealed trait LearningFormat
object LearningFormat {
  case object TechTalk extends LearningFormat
  case object Workshop extends LearningFormat
  case object BrownBag extends LearningFormat
  case object CodeReview extends LearningFormat
}
```

La culture d'innovation continue permet aux équipes bancaires d'expérimenter, d'apprendre et d'évoluer constamment, transformant les défis en opportunités d'amélioration.

