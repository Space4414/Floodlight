#include "FloodlightPrototypeBall.h"
#include "Components/StaticMeshComponent.h"
#include "UObject/ConstructorHelpers.h"

AFloodlightPrototypeBall::AFloodlightPrototypeBall()
{
    PrimaryActorTick.bCanEverTick = false;

    BallMesh = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("BallMesh"));
    RootComponent = BallMesh;

    static ConstructorHelpers::FObjectFinder<UStaticMesh> SphereMesh(TEXT("/Engine/BasicShapes/Sphere.Sphere"));
    if (SphereMesh.Succeeded())
    {
        BallMesh->SetStaticMesh(SphereMesh.Object);
    }

    BallMesh->SetRelativeScale3D(FVector(0.18f));
    BallMesh->SetSimulatePhysics(true);
    BallMesh->SetEnableGravity(true);
    BallMesh->SetLinearDamping(0.15f);
    BallMesh->SetAngularDamping(0.08f);
    BallMesh->SetMassOverrideInKg(NAME_None, 0.43f, true);
    BallMesh->SetCollisionProfileName(TEXT("PhysicsActor"));
}
