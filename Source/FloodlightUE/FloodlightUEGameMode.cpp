#include "FloodlightUEGameMode.h"
#include "FloodlightPrototypePlayer.h"
#include "FloodlightPrototypeBall.h"
#include "Engine/World.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "GameFramework/PlayerController.h"
#include "Components/StaticMeshComponent.h"
#include "UObject/UObjectGlobals.h"

AFloodlightUEGameMode::AFloodlightUEGameMode()
{
    PlayerClass = AFloodlightPrototypePlayer::StaticClass();
    BallClass = AFloodlightPrototypeBall::StaticClass();
}

void AFloodlightUEGameMode::BeginPlay()
{
    Super::BeginPlay();
    SpawnPrototypePitch();
    SpawnTeams();
    SpawnBall();
    SpawnBroadcastCamera();
}

void AFloodlightUEGameMode::SpawnPrototypePitch()
{
    UWorld* World = GetWorld();
    if (!World) return;

    AActor* Pitch = World->SpawnActor<AActor>(AActor::StaticClass(), FVector(0.0f, 0.0f, -12.0f), FRotator::ZeroRotator);
    if (!Pitch) return;

    UStaticMeshComponent* Mesh = NewObject<UStaticMeshComponent>(Pitch, TEXT("PitchSurface"));
    Pitch->SetRootComponent(Mesh);
    Pitch->AddInstanceComponent(Mesh);
    Mesh->RegisterComponent();

    UStaticMesh* CubeMesh = LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube"));
    if (CubeMesh)
    {
        Mesh->SetStaticMesh(CubeMesh);
        Mesh->SetWorldScale3D(FVector(52.5f, 34.0f, 0.12f));
        Mesh->SetCollisionProfileName(TEXT("BlockAll"));
    }
}

void AFloodlightUEGameMode::SpawnTeams()
{
    UWorld* World = GetWorld();
    if (!World || !PlayerClass) return;

    const FLinearColor HomeColor(0.08f, 0.28f, 0.95f, 1.0f);
    const FLinearColor AwayColor(0.88f, 0.08f, 0.06f, 1.0f);

    for (int32 Team = 0; Team < 2; ++Team)
    {
        for (int32 Index = 0; Index < 11; ++Index)
        {
            const float Side = Team == 0 ? -1.0f : 1.0f;
            const float X = Side * (Index == 0 ? 4650.0f : 3000.0f - (Index % 4) * 850.0f);
            const float Y = (static_cast<float>(Index % 4) - 1.5f) * 1150.0f + (Index / 4) * 120.0f;
            const FVector Location(X, Y, 95.0f);

            AFloodlightPrototypePlayer* Player = World->SpawnActor<AFloodlightPrototypePlayer>(
                PlayerClass, Location, FRotator(0.0f, Team == 0 ? 0.0f : 180.0f, 0.0f));

            if (Player)
            {
                Player->SetTeamColor(Team == 0 ? HomeColor : AwayColor);
            }
        }
    }
}

void AFloodlightUEGameMode::SpawnBall()
{
    if (GetWorld() && BallClass)
    {
        GetWorld()->SpawnActor<AFloodlightPrototypeBall>(BallClass, FVector(0.0f, 0.0f, 30.0f), FRotator::ZeroRotator);
    }
}

void AFloodlightUEGameMode::SpawnBroadcastCamera()
{
    UWorld* World = GetWorld();
    if (!World) return;

    ACameraActor* Camera = World->SpawnActor<ACameraActor>(
        FVector(0.0f, -9800.0f, 9000.0f), FRotator(-43.0f, 90.0f, 0.0f));

    if (Camera)
    {
        Camera->GetCameraComponent()->SetFieldOfView(55.0f);
        if (APlayerController* Controller = World->GetFirstPlayerController())
        {
            Controller->SetViewTarget(Camera);
        }
    }
}
