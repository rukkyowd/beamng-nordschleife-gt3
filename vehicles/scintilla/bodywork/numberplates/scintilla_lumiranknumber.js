//all credits go to Agent_Y
angular.module('gaugesScreen', [])
.controller('GaugesScreenController', function($scope, $window) {
  $scope.data = {powered: true}
  // overwriting plain javascript function so we can access from within the controller

  $window.updateData = (data) => {
    $scope.$evalAsync(function() {

        // dark while the ignition is off
        $scope.data.powered = data.powered !== false

        if (data.scintillaLumirankNumber){
            $scope.data.scintillaLumirankNumberVal = ('00' + data.scintillaLumirankNumber.toString()).substr(-3)
        }
    })
 }
});