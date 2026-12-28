#include "FloodlightPrototypePlayer.h"
#include "Components/StaticMeshComponent.h"
#include "UObject/ConstructorHelpers.h"
#include "Materials/MaterialInstanceDynamic.h"

AFloodlightPrototypePlayer::AFloodlightPrototypePlayer()
{
    PrimaryActorTick.bCanEverTick = false;

    SceneRoot = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
    RootComponent = SceneRoot;

    static ConstructorHelpers::FObjectFinder<UStaticMesh> BodyMesh(TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
    static ConstructorHelpers::FObjectFinder<UStaticMesh> HeadMesh(TEXT("/Engine/BasicShapes/Sphere.Sphere"));

    Body = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Body"));
    Body->SetupAttachment(RootComponent);
    if (BodyMesh.Succeeded())
    {
        Body->SetStaticMesh(BodyMesh.Object);
        Body->SetRelativeScale3D(FVector(0.32f, 0.32f, 0.82f));
        Body->SetCollisionProfileName(TEXT("Pawn"));
    }

    Head = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Head"));
    Head->SetupAttachment(RootComponent);
    if (HeadMesh.Succeeded())
    {
        Head->SetStaticMesh(HeadMesh.Object);
        Head->SetRelativeLocation(FVector(0.0f, 0.0f, 96.0f));
        Head->SetRelativeScale3D(FVector(0.24f));
        Head->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    }
}

void AFloodlightPrototypePlayer::SetTeamColor(const FLinearColor& Color)
{
    if (Body && Body->GetMaterial(0))
    {
        UMaterialInstanceDynamic* Material = Body->CreateAndSetMaterialInstanceDynamic(0);
        if (Material)
        {
            Material->SetVectorParameterValue(TEXT("Color"), Color);
            Material->SetVectorParameterValue(TEXT("BaseColor"), Color);
        }
    }
}
