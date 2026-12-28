#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "FloodlightPrototypeBall.generated.h"

UCLASS()
class FLOODLIGHTUE_API AFloodlightPrototypeBall : public AActor
{
    GENERATED_BODY()

public:
    AFloodlightPrototypeBall();

    UPROPERTY(VisibleAnywhere)
    class UStaticMeshComponent* BallMesh;
};
